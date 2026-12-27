package ws

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/gorilla/websocket"
)

func connect(h *Hub, id string) *Client {
	c := &Client{Hub: h, UserID: id, Send: make(chan []byte, 16)}
	h.RegisterClient(c)
	return c
}

func receive(t *testing.T, c *Client, kind string) map[string]any {
	t.Helper()
	select {
	case raw := <-c.Send:
		var msg WSMessage
		if err := json.Unmarshal(raw, &msg); err != nil || msg.Type != kind {
			t.Fatalf("%s expected %s, got %s (%v)", c.UserID, kind, raw, err)
		}
		var data map[string]any
		if err := json.Unmarshal(msg.Payload, &data); err != nil {
			t.Fatal(err)
		}
		return data
	default:
		t.Fatalf("%s did not receive %s", c.UserID, kind)
		return nil
	}
}

type membership map[uuid.UUID]map[string]struct{}

func (m membership) MemberIDs(ctx context.Context, roomID uuid.UUID) (map[string]struct{}, error) {
	if m == nil {
		return nil, errors.New("database unavailable")
	}
	return m[roomID], ctx.Err()
}

func TestRoomEventsCheckMembership(t *testing.T) {
	h := NewHub()
	a, b, outsider := connect(h, "a"), connect(h, "b"), connect(h, "outsider")
	id := uuid.New()
	join := json.RawMessage(`{"room_id":"` + id.String() + `","password":"ignored"}`)
	a.handleRoomJoin(join)
	receive(t, a, MsgError)
	m := membership{id: {"a": {}, "b": {}}}
	h.SetRoomMembership(m)
	outsider.handleRoomJoin(join)
	receive(t, outsider, MsgError)
	if outsider.RoomID() != "" {
		t.Fatal("non-member subscribed")
	}
	a.handleRoomJoin(join)
	receive(t, a, MsgRoomJoin)
	b.handleRoomJoin(join)
	receive(t, b, MsgRoomJoin)
	receive(t, a, MsgRoomJoin)
	chat := json.RawMessage(`{"room_id":"another-room","user_id":"b","content":" hi "}`)
	a.handleRoomChat(chat)
	receive(t, a, MsgRoomChat)
	msg := receive(t, b, MsgRoomChat)
	if msg["room_id"] != id.String() || msg["user_id"] != a.UserID || msg["content"] != "hi" {
		t.Fatalf("unexpected message: %v", msg)
	}

	// The HTTP API removes a membership while the socket remains connected.
	delete(m[id], "b")
	a.handleRoomChat(chat)
	receive(t, a, MsgRoomChat)
	b.handleRoomChat(chat)
	receive(t, b, MsgError)
	b.handlePetAction(json.RawMessage(`{"action":"dance"}`))
	receive(t, b, MsgError)
	a.handlePetAction(json.RawMessage(`{"action":"dance"}`))
	receive(t, a, MsgPetAction)
	h.SetRoomMembership(membership(nil))
	a.handleRoomChat(chat)
	receive(t, a, MsgError)
	h.SetRoomMembership(m)
	delete(m, id)
	a.handleRoomChat(chat)
	receive(t, a, MsgError)
	a.handleRoomLeave()
	if a.RoomID() != "" || len(a.Send)+len(b.Send)+len(outsider.Send) != 0 {
		t.Fatal("unexpected subscription or delivery")
	}
}

func TestPlazaIdentityAndPresence(t *testing.T) {
	h := NewHub()
	a, b := connect(h, "a"), connect(h, "b")
	a.handlePlazaJoin(json.RawMessage("null"))
	receive(t, a, MsgError)
	if a.InPlaza() {
		t.Fatal("null payload joined plaza")
	}
	a.handlePlazaJoin(json.RawMessage(`{"pet_id":"pet_b","user_id":"b","pet_name":"Fox","password":"ignored"}`))
	join := receive(t, a, MsgPlazaJoin)
	if join["pet_id"] != "pet_a" || join["user_id"] != "a" || join["name"] != "Fox" || join["password"] != nil {
		t.Fatalf("unexpected join: %v", join)
	}
	for _, kind := range []string{MsgPetUpdate, MsgPlazaInteract, MsgPetAction} {
		a.handleMessage(WSMessage{Type: kind, Payload: json.RawMessage("null")})
		receive(t, a, MsgError)
	}
	second := connect(h, "a")
	second.handlePlazaJoin(json.RawMessage("{}"))
	receive(t, second, MsgPlazaJoin)
	if ids := h.PlazaUserIDs(); len(ids) != 1 || ids[0] != "a" {
		t.Fatalf("unexpected plaza users: %v", ids)
	}
	b.handlePlazaJoin(json.RawMessage("{}"))
	receive(t, a, MsgPlazaJoin)
	receive(t, b, MsgPlazaJoin)
	h.UnregisterClient(second)
	if !h.IsUserOnline("a") || len(b.Send) != 0 {
		t.Fatal("active user disappeared on another session's disconnect")
	}
	h.UnregisterClient(a)
	leave := receive(t, b, MsgPlazaLeave)
	if leave["pet_id"] != "pet_a" || h.IsUserOnline("a") {
		t.Fatal("missing final leave")
	}
}

func TestHubConcurrentBroadcastAndClose(t *testing.T) {
	h := NewHub()
	var wg sync.WaitGroup
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; j < 50; j++ {
				c := connect(h, "user")
				c.handlePlazaJoin(json.RawMessage("{}"))
				h.BroadcastToPlaza([]byte("plaza"))
				h.PlazaUserIDs()
				h.SendToUser("user", []byte("private"))
				h.UnregisterClient(c)
				h.UnregisterClient(c)
				if h.SendToClient(c, []byte("late")) {
					t.Error("delivered to closed session")
				}
			}
		}()
	}
	wg.Wait()
	if h.IsUserOnline("user") || len(h.PlazaUserIDs()) != 0 {
		t.Fatal("leaked membership")
	}
}

func TestIdleSocketExpires(t *testing.T) {
	h := NewHub()
	done := make(chan struct{})
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer close(done)
		upgrader := websocket.Upgrader{}
		conn, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			t.Error(err)
			return
		}
		c := &Client{Hub: h, Conn: conn, UserID: "user", Send: make(chan []byte, 1), ExpiresAt: time.Now().Add(50 * time.Millisecond)}
		h.RegisterClient(c)
		go c.WritePump()
		c.ReadPump()
	}))
	defer s.Close()
	conn, _, err := websocket.DefaultDialer.Dial("ws"+strings.TrimPrefix(s.URL, "http"), nil)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	select {
	case <-done:
		if h.IsUserOnline("user") {
			t.Fatal("expired user is still online")
		}
	case <-time.After(3 * time.Second):
		t.Fatal("expired connection not closed")
	}
}
