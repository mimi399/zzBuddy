package handler

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

func TestRoomInputValidation(t *testing.T) {
	handler := NewRoomHandler(nil)
	id := uuid.NewString()
	for _, test := range []struct {
		name   string
		body   string
		handle gin.HandlerFunc
	}{
		{"blank room", `{"name":"  ","is_public":true}`, handler.CreateRoom},
		{"private requires password", `{"name":"test","is_public":false}`, handler.CreateRoom},
		{"negative capacity", `{"name":"test","is_public":true,"max_members":-1}`, handler.CreateRoom},
		{"excess capacity", `{"name":"test","is_public":true,"max_members":501}`, handler.CreateRoom},
		{"long password", `{"name":"test","password":"` + strings.Repeat("密", 25) + `"}`, handler.CreateRoom},
		{"malformed join", `{"password":`, handler.JoinRoom},
		{"long join password", `{"password":"` + strings.Repeat("密", 25) + `"}`, handler.JoinRoom},
	} {
		t.Run(test.name, func(t *testing.T) {
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Request = httptest.NewRequest(http.MethodPost, "/", strings.NewReader(test.body))
			c.Set("user_id", id)
			c.Params = gin.Params{{Key: "id", Value: id}}
			test.handle(c)
			if w.Code != http.StatusBadRequest {
				t.Fatalf("got %d: %s", w.Code, w.Body.String())
			}
		})
	}
}
