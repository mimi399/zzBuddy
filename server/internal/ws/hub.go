package ws

import (
	"context"
	"encoding/json"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/gorilla/websocket"
)

// MessageType constants for WebSocket messages
const (
	// Plaza messages
	MsgPlazaJoin     = "plaza:join"
	MsgPlazaLeave    = "plaza:leave"
	MsgPlazaChat     = "plaza:chat"
	MsgPlazaInteract = "plaza:interact"

	// Room messages
	MsgRoomJoin  = "room:join"
	MsgRoomLeave = "room:leave"
	MsgRoomChat  = "room:chat"

	// Private messages
	MsgPrivateChat = "private:chat"

	// Friend messages
	MsgFriendOnline  = "friend:online"
	MsgFriendRequest = "friend:request"

	// Pet messages
	MsgPetUpdate = "pet:update"
	MsgPetAction = "pet:action"

	// System messages
	MsgError = "error"
)

const (
	maxMessageSize = 64 * 1024 // 64KB
	writeWait      = 10 * time.Second
	pongWait       = 65 * time.Second
	pingPeriod     = 30 * time.Second
)

// WSMessage represents a WebSocket message
type WSMessage struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload"`
}

// Client represents an authenticated connection. Hub.mu guards membership and
// all sends/closes on Send. UserID and ExpiresAt are immutable.
type Client struct {
	Hub       *Hub
	Conn      *websocket.Conn
	Send      chan []byte
	UserID    string
	ExpiresAt time.Time
	roomID    string
}

// PetID is a stable presence key shared by the user's web and desktop sessions.
func (c *Client) PetID() string {
	return "pet_" + c.UserID
}

// RoomID returns the client's current room id.
func (c *Client) RoomID() string {
	c.Hub.mu.RLock()
	defer c.Hub.mu.RUnlock()
	return c.roomID
}

// InPlaza reports whether the client is currently in the plaza.
func (c *Client) InPlaza() bool {
	c.Hub.mu.RLock()
	defer c.Hub.mu.RUnlock()
	_, ok := c.Hub.plaza[c]
	return ok
}

// RoomMembership provides a single snapshot for both the sender and recipients.
type RoomMembership interface {
	MemberIDs(context.Context, uuid.UUID) (map[string]struct{}, error)
}

type Hub struct {
	mu     sync.RWMutex
	byUser map[string]map[*Client]struct{}
	plaza  map[*Client]struct{}
	rooms  RoomMembership
}

func NewHub() *Hub {
	return &Hub{
		byUser: make(map[string]map[*Client]struct{}),
		plaza:  make(map[*Client]struct{}),
	}
}

func (h *Hub) SetRoomMembership(rooms RoomMembership) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.rooms = rooms
}

// RegisterClient finishes registration before the pumps can process a message.
func (h *Hub) RegisterClient(c *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.byUser[c.UserID] == nil {
		h.byUser[c.UserID] = make(map[*Client]struct{})
	}
	h.byUser[c.UserID][c] = struct{}{}
}

func (h *Hub) UnregisterClient(c *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()
	sessions := h.byUser[c.UserID]
	if _, ok := sessions[c]; !ok {
		return
	}
	h.leavePlazaLocked(c)
	delete(sessions, c)
	if len(sessions) == 0 {
		delete(h.byUser, c.UserID)
	}
	c.roomID = ""
	close(c.Send)
}

func (h *Hub) enterPlaza(c *Client, msg []byte) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if _, ok := h.byUser[c.UserID][c]; !ok {
		return
	}
	for other := range h.byUser[c.UserID] {
		if _, ok := h.plaza[other]; ok {
			h.plaza[c] = struct{}{}
			sendLocked(c, msg)
			return
		}
	}
	h.plaza[c] = struct{}{}
	h.broadcastPlazaLocked(msg)
}

func (h *Hub) leavePlazaLocked(c *Client) {
	if _, ok := h.plaza[c]; !ok {
		return
	}
	delete(h.plaza, c)
	for other := range h.byUser[c.UserID] {
		if _, ok := h.plaza[other]; ok {
			return
		}
	}
	if msg, ok := marshalMessage(MsgPlazaLeave, map[string]string{
		"user_id": c.UserID,
		"pet_id":  c.PetID(),
	}); ok {
		h.broadcastPlazaLocked(msg)
	}
}

func (h *Hub) PlazaUserIDs() []string {
	h.mu.RLock()
	defer h.mu.RUnlock()
	seen := make(map[string]struct{}, len(h.plaza))
	users := make([]string, 0, len(h.plaza))
	for c := range h.plaza {
		if _, exists := seen[c.UserID]; !exists {
			seen[c.UserID] = struct{}{}
			users = append(users, c.UserID)
		}
	}
	return users
}

// sendLocked performs a non-blocking send. Caller must hold at least RLock.
func sendLocked(client *Client, message []byte) bool {
	select {
	case client.Send <- message:
		return true
	default:
		return false
	}
}

// BroadcastToPlaza sends a message to all clients in the plaza.
func (h *Hub) BroadcastToPlaza(message []byte) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	h.broadcastPlazaLocked(message)
}

func (h *Hub) broadcastPlazaLocked(message []byte) {
	for client := range h.plaza {
		sendLocked(client, message)
	}
}

// SendToUser sends a message to all sessions of a specific user.
func (h *Hub) SendToUser(userID string, message []byte) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()

	delivered := false
	for client := range h.byUser[userID] {
		if sendLocked(client, message) {
			delivered = true
		}
	}
	return delivered
}

// SendToClient sends a message to a specific connected client.
func (h *Hub) SendToClient(client *Client, message []byte) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()

	if _, ok := h.byUser[client.UserID][client]; !ok {
		return false
	}
	return sendLocked(client, message)
}

// GetOnlineUsers returns list of online user IDs
func (h *Hub) GetOnlineUsers() []string {
	h.mu.RLock()
	defer h.mu.RUnlock()

	users := make([]string, 0, len(h.byUser))
	for userID := range h.byUser {
		users = append(users, userID)
	}
	return users
}

// IsUserOnline checks if a user is online
func (h *Hub) IsUserOnline(userID string) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()
	_, ok := h.byUser[userID]
	return ok
}

// ReadPump pumps messages from the WebSocket connection to the hub.
func (c *Client) ReadPump() {
	defer func() {
		c.Hub.UnregisterClient(c)
		c.Conn.Close()
	}()

	c.Conn.SetReadLimit(maxMessageSize)
	_ = c.Conn.SetReadDeadline(time.Now().Add(pongWait))
	c.Conn.SetPongHandler(func(string) error {
		return c.Conn.SetReadDeadline(time.Now().Add(pongWait))
	})

	for {
		_, message, err := c.Conn.ReadMessage()
		if err != nil || c.expired() {
			break
		}

		var msg WSMessage
		if err := json.Unmarshal(message, &msg); err != nil {
			c.SendError("Invalid message format")
			continue
		}

		c.handleMessage(msg)
	}
}

func (c *Client) expired() bool {
	return !c.ExpiresAt.IsZero() && !time.Now().Before(c.ExpiresAt)
}

// WritePump pumps messages from the hub to the WebSocket connection.
func (c *Client) WritePump() {
	ticker := time.NewTicker(pingPeriod)
	var expiry <-chan time.Time
	if !c.ExpiresAt.IsZero() {
		timer := time.NewTimer(time.Until(c.ExpiresAt))
		defer timer.Stop()
		expiry = timer.C
	}
	defer func() {
		ticker.Stop()
		c.Conn.Close()
	}()

	for {
		select {
		case <-expiry:
			return
		case message, ok := <-c.Send:
			if c.expired() {
				return
			}
			_ = c.Conn.SetWriteDeadline(time.Now().Add(writeWait))
			if !ok {
				_ = c.Conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.Conn.WriteMessage(websocket.TextMessage, message); err != nil {
				return
			}
		case <-ticker.C:
			_ = c.Conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := c.Conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

// SendError sends an error message to the client.
func (c *Client) SendError(msg string) {
	if data, ok := marshalMessage(MsgError, map[string]string{"error": msg}); ok {
		c.Hub.SendToClient(c, data)
	}
}

// handleMessage handles incoming WebSocket messages
func (c *Client) handleMessage(msg WSMessage) {
	switch msg.Type {
	case MsgPlazaJoin:
		c.handlePlazaJoin(msg.Payload)
	case MsgPlazaLeave:
		c.handlePlazaLeave()
	case MsgPlazaChat:
		c.handlePlazaChat(msg.Payload)
	case MsgPlazaInteract:
		c.handlePlazaInteract(msg.Payload)
	case MsgRoomJoin:
		c.handleRoomJoin(msg.Payload)
	case MsgRoomLeave:
		c.handleRoomLeave()
	case MsgRoomChat:
		c.handleRoomChat(msg.Payload)
	case MsgPrivateChat:
		c.handlePrivateChat(msg.Payload)
	case MsgPetUpdate:
		c.handlePetUpdate(msg.Payload)
	case MsgPetAction:
		c.handlePetAction(msg.Payload)
	default:
		c.SendError("Unknown message type: " + msg.Type)
	}
}
