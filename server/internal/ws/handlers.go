package ws

import (
	"bytes"
	"context"
	"encoding/json"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
)

const (
	maxChatContentLen = 1000
	maxIDLen          = 128
	maxNameLen        = 64
)

// PlazaJoinPayload represents plaza join data
type PlazaJoinPayload struct {
	UserID    string  `json:"user_id"`
	PetID     string  `json:"pet_id"`
	PetName   string  `json:"pet_name"`
	Name      string  `json:"name,omitempty"`
	SkinID    string  `json:"skin_id,omitempty"`
	PositionX float64 `json:"position_x"`
	PositionY float64 `json:"position_y"`
}

// ChatPayload represents chat message data
type ChatPayload struct {
	Content string `json:"content"`
}

// RoomJoinPayload represents room join data
type RoomJoinPayload struct {
	RoomID string `json:"room_id"`
}

// PrivateChatPayload represents private chat data
type PrivateChatPayload struct {
	TargetUserID string `json:"target_user_id"`
	Content      string `json:"content"`
}

// PetUpdatePayload represents pet update data
type PetUpdatePayload struct {
	UserID    string  `json:"user_id"`
	PetID     string  `json:"pet_id"`
	PositionX float64 `json:"position_x"`
	PositionY float64 `json:"position_y"`
	Status    string  `json:"status"`
}

// PetActionPayload represents pet action data
type PetActionPayload struct {
	UserID   string         `json:"user_id"`
	PetID    string         `json:"pet_id"`
	RoomID   string         `json:"room_id,omitempty"`
	Action   string         `json:"action"`
	TargetID string         `json:"target_id,omitempty"`
	Data     map[string]any `json:"data,omitempty"`
}

func marshalMessage(msgType string, payload any) ([]byte, bool) {
	data, err := json.Marshal(struct {
		Type    string `json:"type"`
		Payload any    `json:"payload"`
	}{msgType, payload})
	return data, err == nil
}

// JSON null unmarshals into structs without an error. Require an object and
// relay only known fields so clients can rely on their types.
func decodeObject(raw json.RawMessage, dst any) bool {
	raw = bytes.TrimSpace(raw)
	return len(raw) > 0 && raw[0] == '{' && json.Unmarshal(raw, dst) == nil
}

func validChatContent(content string) (string, bool) {
	content = strings.TrimSpace(content)
	if content == "" || !utf8.ValidString(content) {
		return "", false
	}
	if utf8.RuneCountInString(content) > maxChatContentLen {
		return "", false
	}
	return content, true
}

func truncate(s string, max int) string {
	s = strings.TrimSpace(s)
	if utf8.RuneCountInString(s) <= max {
		return s
	}
	runes := []rune(s)
	return string(runes[:max])
}

// handlePlazaJoin handles plaza join message
func (c *Client) handlePlazaJoin(payload json.RawMessage) {
	var data PlazaJoinPayload
	if !decodeObject(payload, &data) {
		c.SendError("Invalid plaza join payload")
		return
	}
	data.UserID, data.PetID = c.UserID, c.PetID()
	data.PetName = truncate(data.PetName, maxNameLen)
	data.Name = truncate(data.Name, maxNameLen)
	if data.Name == "" {
		data.Name = data.PetName
	}
	data.SkinID = truncate(data.SkinID, maxIDLen)
	if msg, ok := marshalMessage(MsgPlazaJoin, data); ok {
		c.Hub.enterPlaza(c, msg)
	}
}

// handlePlazaLeave handles plaza leave message
func (c *Client) handlePlazaLeave() {
	c.Hub.mu.Lock()
	defer c.Hub.mu.Unlock()
	c.Hub.leavePlazaLocked(c)
}

// handlePlazaChat handles plaza chat message
func (c *Client) handlePlazaChat(payload json.RawMessage) {
	if !c.InPlaza() {
		c.SendError("Not in plaza")
		return
	}

	var data ChatPayload
	if err := json.Unmarshal(payload, &data); err != nil {
		c.SendError("Invalid chat payload")
		return
	}
	content, ok := validChatContent(data.Content)
	if !ok {
		c.SendError("Invalid chat content")
		return
	}

	if msg, ok := marshalMessage(MsgPlazaChat, map[string]interface{}{
		"user_id": c.UserID,
		"pet_id":  c.PetID(),
		"content": content,
	}); ok {
		c.Hub.BroadcastToPlaza(msg)
	}
}

// handlePlazaInteract handles pet interaction in plaza
func (c *Client) handlePlazaInteract(payload json.RawMessage) {
	if !c.InPlaza() {
		c.SendError("Not in plaza")
		return
	}
	c.sendAction(MsgPlazaInteract, payload)
}

// REST owns persistent membership, password and capacity checks. A socket
// only subscribes to an existing membership.
func (c *Client) handleRoomJoin(payload json.RawMessage) {
	var data RoomJoinPayload
	if !decodeObject(payload, &data) {
		c.SendError("Invalid room join payload")
		return
	}
	id, err := uuid.Parse(data.RoomID)
	if err != nil || id == uuid.Nil {
		c.SendError("Invalid room id")
		return
	}
	c.sendRoomEvent(MsgRoomJoin, id.String(), map[string]string{
		"user_id": c.UserID, "room_id": id.String(),
	})
}

// handleRoomLeave handles room leave message
func (c *Client) handleRoomLeave() {
	c.Hub.mu.Lock()
	roomID := c.roomID
	c.roomID = ""
	c.Hub.mu.Unlock()
	if roomID == "" {
		return
	}

	c.sendRoomEvent(MsgRoomLeave, roomID, map[string]string{
		"user_id": c.UserID, "room_id": roomID,
	})
}

// handleRoomChat handles room chat message
func (c *Client) handleRoomChat(payload json.RawMessage) {
	roomID := c.RoomID()
	if roomID == "" {
		c.SendError("Not in a room")
		return
	}

	var data ChatPayload
	if err := json.Unmarshal(payload, &data); err != nil {
		c.SendError("Invalid chat payload")
		return
	}
	content, ok := validChatContent(data.Content)
	if !ok {
		c.SendError("Invalid chat content")
		return
	}

	c.sendRoomEvent(MsgRoomChat, roomID, map[string]string{
		"user_id": c.UserID,
		"room_id": roomID,
		"content": content,
	})
}

// Check both ends on every event. A REST leave or room deletion immediately
// invalidates existing subscriptions without per-recipient database requests.
func (c *Client) sendRoomEvent(kind, roomID string, payload any) {
	h := c.Hub
	h.mu.RLock()
	rooms := h.rooms
	h.mu.RUnlock()
	if rooms == nil {
		c.SendError("Room service unavailable")
		return
	}
	id, err := uuid.Parse(roomID)
	if err != nil {
		c.SendError("Invalid room id")
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	members, err := rooms.MemberIDs(ctx, id)
	if err != nil {
		c.SendError("Room service unavailable")
		return
	}
	if _, member := members[c.UserID]; !member {
		if kind != MsgRoomLeave {
			c.SendError("Room membership required")
		}
		return
	}
	msg, ok := marshalMessage(kind, payload)
	if !ok {
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	if _, active := h.byUser[c.UserID][c]; !active || c.expired() {
		return
	}
	if kind == MsgRoomJoin {
		c.roomID = roomID
	}
	for uid := range members {
		for recipient := range h.byUser[uid] {
			if recipient.roomID == roomID {
				sendLocked(recipient, msg)
			}
		}
	}
}

// handlePrivateChat handles private chat message
func (c *Client) handlePrivateChat(payload json.RawMessage) {
	var data PrivateChatPayload
	if err := json.Unmarshal(payload, &data); err != nil {
		c.SendError("Invalid private chat payload")
		return
	}
	target := truncate(data.TargetUserID, maxIDLen)
	if target == "" || target == c.UserID {
		c.SendError("Invalid target user")
		return
	}
	content, ok := validChatContent(data.Content)
	if !ok {
		c.SendError("Invalid chat content")
		return
	}

	chatMsg, ok := marshalMessage(MsgPrivateChat, map[string]interface{}{
		"from_user_id": c.UserID,
		"content":      content,
	})
	if !ok {
		c.SendError("Failed to encode message")
		return
	}

	if !c.Hub.SendToUser(target, chatMsg) {
		c.SendError("User not online")
	}
}

// handlePetUpdate handles pet position/status update
func (c *Client) handlePetUpdate(payload json.RawMessage) {
	if !c.InPlaza() {
		return
	}
	var data PetUpdatePayload
	if !decodeObject(payload, &data) {
		c.SendError("Invalid pet update payload")
		return
	}
	data.UserID, data.PetID = c.UserID, c.PetID()
	data.Status = truncate(data.Status, maxNameLen)
	if msg, ok := marshalMessage(MsgPetUpdate, data); ok {
		c.Hub.BroadcastToPlaza(msg)
	}
}

// handlePetAction handles pet action
func (c *Client) handlePetAction(payload json.RawMessage) {
	if !c.InPlaza() && c.RoomID() == "" {
		return
	}
	c.sendAction(MsgPetAction, payload)
}

func (c *Client) sendAction(kind string, payload json.RawMessage) {
	var data PetActionPayload
	if !decodeObject(payload, &data) || strings.TrimSpace(data.Action) == "" {
		c.SendError("Invalid action payload")
		return
	}
	data.UserID, data.PetID = c.UserID, c.PetID()
	data.Action = truncate(data.Action, maxNameLen)
	data.TargetID = truncate(data.TargetID, maxIDLen)
	data.RoomID = ""
	if c.InPlaza() {
		if msg, ok := marshalMessage(kind, data); ok {
			c.Hub.BroadcastToPlaza(msg)
		}
		return
	}
	if roomID := c.RoomID(); roomID != "" {
		data.RoomID = roomID
		c.sendRoomEvent(kind, roomID, data)
	}
}
