package api

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/testdb"
	"github.com/ccbuddy/server/internal/ws"
	"github.com/ccbuddy/server/pkg/llm"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/gorilla/websocket"
)

func request(router http.Handler, method, path, token, body string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	return w
}

func TestDatabaseUnavailable(t *testing.T) {
	r := SetupRouter("test", 1, ws.NewHub(), llm.NewGateway(llm.LLMConfig{}))
	for _, path := range []string{"/api/auth/login", "/api/auth/register", "/api/pet", "/api/pet/sync"} {
		if w := request(r, "POST", path, "", "{}"); w.Code != 503 || !strings.Contains(w.Body.String(), `"success":false`) {
			t.Errorf("%s returned %d: %s", path, w.Code, w.Body)
		}
	}
	if w := request(r, "GET", "/health", "", ""); w.Code != 503 {
		t.Fatal("database outage reported as healthy")
	}
	if w := request(r, "POST", "/api/llm/chat", "", "{}"); w.Code != 401 {
		t.Fatal("LLM endpoint must still require authentication")
	}
	if w := request(r, "POST", "/api/llm/chat", "", strings.Repeat(" ", (2<<20)+1)); w.Code != 413 {
		t.Fatal("oversized request accepted")
	}
}

func TestWebSocketHandshake(t *testing.T) {
	var logs bytes.Buffer
	old := gin.DefaultWriter
	gin.DefaultWriter = &logs
	defer func() { gin.DefaultWriter = old }()
	t.Setenv("CORS_ALLOWED_ORIGINS", "http://localhost:3000")
	r := SetupRouter("test", 1, ws.NewHub(), llm.NewGateway(llm.LLMConfig{}))
	uid := uuid.NewString()
	token, _, err := utils.NewJWTManager("test", 1).GenerateToken(uid, "user", "user@example.org")
	if err != nil {
		t.Fatal(err)
	}
	w := request(r, "GET", "/ws?token="+token, "", "")
	if w.Code != 400 || strings.Contains(logs.String(), token) {
		t.Fatal("invalid upgrade accepted or credential leaked to logs")
	}
	if request(r, "GET", "/ws", "", "").Code != 401 {
		t.Fatal("unauthenticated socket")
	}
	gin.DefaultWriter = old
	s := httptest.NewServer(SetupRouter("test", 1, ws.NewHub(), llm.NewGateway(llm.LLMConfig{})))
	defer s.Close()
	addr := "ws" + strings.TrimPrefix(s.URL, "http") + "/ws"
	_, resp, err := websocket.DefaultDialer.Dial(addr+"?token="+token, http.Header{"Origin": {"https://other.example"}})
	if err == nil || resp == nil || resp.StatusCode != 403 {
		t.Fatal("origin policy not applied")
	}
	resp.Body.Close()
	for _, native := range []bool{false, true} {
		url := addr + "?token=" + token
		header := http.Header{"Origin": {"http://localhost:3000"}}
		if native {
			url = addr
			header = http.Header{"Authorization": {"Bearer " + token}}
		}
		c, _, err := websocket.DefaultDialer.Dial(url, header)
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		c.SetReadDeadline(time.Now().Add(3 * time.Second))
		if err := c.WriteMessage(websocket.TextMessage, []byte(`{"type":"plaza:join","payload":{}}`)); err != nil {
			t.Fatal(err)
		}
		var msg struct {
			Payload struct {
				UserID string `json:"user_id"`
			} `json:"payload"`
		}
		if err := c.ReadJSON(&msg); err != nil || msg.Payload.UserID != uid {
			t.Fatalf("missing plaza acknowledgement: %v", err)
		}
	}
}

func TestAccountAndPetLifecycle(t *testing.T) {
	db := testdb.Open(t)
	hub := ws.NewHub()
	r := SetupRouterWithDB("test", 1, db, hub, llm.NewGateway(llm.LLMConfig{}))
	var token string
	do := func(method, path, body string, status int) json.RawMessage {
		t.Helper()
		w := request(r, method, path, token, body)
		if w.Code != status {
			t.Fatalf("%s %s: got %d, want %d: %s", method, path, w.Code, status, w.Body)
		}
		var resp struct {
			Success bool            `json:"success"`
			Data    json.RawMessage `json:"data"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &resp); err != nil || resp.Success != (status == 200) {
			t.Fatalf("invalid API response for %s: %v", path, err)
		}
		return resp.Data
	}
	do("POST", "/api/pet", "{}", 401)
	registration := `{"username":" tester ","email":"Test@example.org","password":"test-password"}`
	do("POST", "/api/auth/register", registration, 200)
	do("POST", "/api/auth/register", registration, 409)
	var login model.LoginResponse
	if err := json.Unmarshal(do("POST", "/api/auth/login", `{"email":"test@example.org","password":"test-password"}`, 200), &login); err != nil || login.User == nil || login.Token == "" {
		t.Fatalf("login: %v", err)
	}
	token = login.Token
	do("POST", "/api/auth/refresh", "{}", 200)
	do("GET", "/api/pet", "", 404)
	do("POST", "/api/pet", `{"name":" ","species":"fox"}`, 400)
	adoption := `{"name":" 小布 ","species":"fox","level":9,"image_url":"ignored"}`
	codes := make(chan int, 2)
	for i := 0; i < 2; i++ {
		go func() { codes <- request(r, "POST", "/api/pet", token, adoption).Code }()
	}
	a, b := <-codes, <-codes
	if (a != 200 || b != 409) && (a != 409 || b != 200) {
		t.Fatalf("simultaneous adoptions: %d %d", a, b)
	}
	getPet := func() model.Pet {
		t.Helper()
		var p model.Pet
		if err := json.Unmarshal(do("GET", "/api/pet", "", 200), &p); err != nil {
			t.Fatal(err)
		}
		return p
	}
	pet := getPet()
	if pet.UserID != login.User.ID || pet.Name != "小布" || pet.Level != 1 || pet.ImageURL != "" || pet.Stats["energy"] != 100 {
		t.Fatal("wrong defaults or owner")
	}
	do("POST", "/api/pet/sync", `{"pet":{"experience":72,"memory":[{"content":"private memory"}]}}`, 200)
	do("POST", "/api/pet/sync", fmt.Sprintf(`{"pet":{"id":"%s","user_id":"%s","image_url":"ignored","stats":{"energy":45}}}`, uuid.New(), uuid.New()), 200)
	do("PUT", "/api/pet", `{"name":"New","level":9}`, 200)
	do("POST", "/api/pet/sync", `{"pet":{"name":"`+strings.Repeat("狐", 51)+`"}}`, 400)
	current := getPet()
	if current.ID != pet.ID || current.UserID != pet.UserID || current.Name != "New" || current.Level != 1 || current.Experience != 72 || current.ImageURL != "" || len(current.Memory) != 1 || current.Stats["energy"] != 45 || current.Stats["hunger"] != 100 {
		t.Fatalf("unexpected partial sync: %+v", current)
	}
	do("POST", "/api/pet/sync", `{"pet":{"experience":0,"memory":[]}}`, 200)
	if p := getPet(); p.Experience != 0 || len(p.Memory) != 0 {
		t.Fatal("explicit zero/empty values ignored")
	}
	for _, path := range []string{"/api/friends", "/api/friends/requests", "/api/plaza/pets", "/api/plaza/messages"} {
		if string(do("GET", path, "", 200)) != "[]" {
			t.Fatalf("%s should return []", path)
		}
	}
	s := httptest.NewServer(r)
	defer s.Close()
	c, _, err := websocket.DefaultDialer.Dial("ws"+strings.TrimPrefix(s.URL, "http")+"/ws?token="+token, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	c.SetReadDeadline(time.Now().Add(3 * time.Second))
	if err := c.WriteMessage(websocket.TextMessage, []byte(`{"type":"plaza:join","payload":{}}`)); err != nil {
		t.Fatal(err)
	}
	if _, _, err := c.ReadMessage(); err != nil {
		t.Fatal(err)
	}
	data := do("GET", "/api/plaza/pets", "", 200)
	var public []model.PetPublic
	if err := json.Unmarshal(data, &public); err != nil || len(public) != 1 || public[0].ID != pet.ID.String() || public[0].OwnerID != login.User.ID.String() || bytes.Contains(data, []byte("memory")) {
		t.Fatalf("wrong public pet list: %s", data)
	}
}
