package llm

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestStreamProviders(t *testing.T) {
	for _, tt := range []struct{ name, path, stream string }{
		{"openai", "/chat/completions", ": ping\r\n\r\ndata: {\"choices\":[{\"delta\":{\"content\":\"你好\"}}]}\r\n\r\ndata: [DONE]\n\n"},
		{"claude", "/messages", `event: content_block_delta
data: {"type":"content_block_delta","delta":{"text":"你好"}}

event: message_stop
data: {"type":"message_stop"}

`},
		{"ollama", "/api/chat", `{"message":{"content":"你好"},"done":false}
{"message":{},"done":true}
`},
	} {
		t.Run(tt.name, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				var input struct {
					Model     string `json:"model"`
					Stream    bool   `json:"stream"`
					MaxTokens int    `json:"max_tokens"`
					Options   struct {
						NumPredict int `json:"num_predict"`
					} `json:"options"`
				}
				if err := json.NewDecoder(r.Body).Decode(&input); err != nil {
					t.Error(err)
				}
				if r.URL.Path != tt.path || !input.Stream || input.Model != "default" {
					t.Error("incorrect streaming request")
				}
				if tt.name == "ollama" && input.Options.NumPredict != 23 || tt.name != "ollama" && input.MaxTokens != 23 {
					t.Error("token limit missing")
				}
				io.WriteString(w, tt.stream)
			}))
			defer srv.Close()
			g := NewGateway(LLMConfig{Providers: map[string]ProviderConfig{
				tt.name: {Enabled: true, BaseURL: srv.URL, DefaultModel: "default"},
			}})
			ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
			defer cancel()
			req := &ChatRequest{Messages: []Message{{Role: "user", Content: "你好"}}, MaxTokens: 23}
			ch, err := g.Stream(ctx, "", req)
			if err != nil {
				t.Fatal(err)
			}
			var out strings.Builder
			done := 0
			for part := range ch {
				if part.Done {
					done++
				}
				out.WriteString(part.Content)
			}
			if out.String() != "你好" || done != 1 || req.Model != "" || req.Stream {
				t.Fatalf("stream=%q done=%d request=%+v", out.String(), done, req)
			}
		})
	}
}

func TestStreamCancellation(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = io.Copy(io.Discard, r.Body)
		fmt.Fprintln(w, "data: {\"choices\":[{\"delta\":{\"content\":\"a\"}}]}")
		w.(http.Flusher).Flush()
		<-r.Context().Done()
	}))
	defer srv.Close()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	ch, err := NewOpenAIProvider("test", srv.URL, "", "default", 5).Stream(ctx, &ChatRequest{})
	if err != nil {
		t.Fatal(err)
	}
	if chunk := <-ch; chunk.Content != "a" {
		t.Fatal("no initial content")
	}
	cancel()
	select {
	case _, ok := <-ch:
		if ok {
			t.Fatal("unexpected chunk after cancellation")
		}
	case <-time.After(2 * time.Second):
		t.Fatal("reader remained blocked after cancellation")
	}
}
