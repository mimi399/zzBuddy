package llm

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// ClaudeProvider implements LLMProvider for Anthropic Claude API
type ClaudeProvider struct {
	baseURL      string
	apiKey       string
	defaultModel string
	timeout      time.Duration
	client       *http.Client
}

// NewClaudeProvider creates a new Claude provider
func NewClaudeProvider(baseURL, apiKey, defaultModel string, timeout int) *ClaudeProvider {
	if baseURL == "" {
		baseURL = "https://api.anthropic.com/v1"
	}
	return &ClaudeProvider{
		baseURL:      strings.TrimRight(baseURL, "/"),
		apiKey:       apiKey,
		defaultModel: defaultModel,
		timeout:      time.Duration(timeout) * time.Second,
		client: &http.Client{
			Timeout: time.Duration(timeout) * time.Second,
		},
	}
}

// claudeRequest represents a Claude API request
type claudeRequest struct {
	Model       string          `json:"model"`
	MaxTokens   int             `json:"max_tokens"`
	Messages    []claudeMessage `json:"messages"`
	System      string          `json:"system,omitempty"`
	Temperature float64         `json:"temperature,omitempty"`
	Stream      bool            `json:"stream"`
}

// claudeMessage represents a Claude message
type claudeMessage struct {
	Role    string `json:"role"`
	Content string `json:"content"`
}

// claudeResponse represents a Claude API response
type claudeResponse struct {
	ID      string `json:"id"`
	Type    string `json:"type"`
	Role    string `json:"role"`
	Content []struct {
		Type string `json:"type"`
		Text string `json:"text"`
	} `json:"content"`
	Model      string `json:"model"`
	StopReason string `json:"stop_reason"`
	Usage      struct {
		InputTokens  int `json:"input_tokens"`
		OutputTokens int `json:"output_tokens"`
	} `json:"usage"`
}

func (p *ClaudeProvider) buildRequest(req *ChatRequest, stream bool) claudeRequest {
	claudeMessages := make([]claudeMessage, 0, len(req.Messages))
	var systemPrompt string
	for _, msg := range req.Messages {
		if msg.Role == "system" {
			systemPrompt = msg.Content
			continue
		}
		claudeMessages = append(claudeMessages, claudeMessage{
			Role:    msg.Role,
			Content: msg.Content,
		})
	}

	model := req.Model
	if model == "" {
		model = p.defaultModel
	}
	maxTokens := 4096
	if req.MaxTokens > 0 {
		maxTokens = req.MaxTokens
	}

	return claudeRequest{
		Model:       model,
		MaxTokens:   maxTokens,
		Messages:    claudeMessages,
		System:      systemPrompt,
		Temperature: req.Temperature,
		Stream:      stream,
	}
}

func (p *ClaudeProvider) newHTTPRequest(ctx context.Context, body []byte) (*http.Request, error) {
	httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, p.baseURL+"/messages", bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	httpReq.Header.Set("Content-Type", "application/json")
	httpReq.Header.Set("x-api-key", p.apiKey)
	httpReq.Header.Set("anthropic-version", "2023-06-01")
	return httpReq, nil
}

// Chat sends a chat completion request
func (p *ClaudeProvider) Chat(ctx context.Context, req *ChatRequest) (*ChatResponse, error) {
	claudeReq := p.buildRequest(req, false)
	body, err := json.Marshal(claudeReq)
	if err != nil {
		return nil, err
	}

	httpReq, err := p.newHTTPRequest(ctx, body)
	if err != nil {
		return nil, err
	}

	resp, err := p.client.Do(httpReq)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		var errResp struct {
			Error struct {
				Message string `json:"message"`
			} `json:"error"`
		}
		_ = json.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(&errResp)
		if errResp.Error.Message != "" {
			return nil, fmt.Errorf("Claude API error: %s", errResp.Error.Message)
		}
		return nil, fmt.Errorf("Claude API error: status %d", resp.StatusCode)
	}

	var claudeResp claudeResponse
	if err := json.NewDecoder(io.LimitReader(resp.Body, 8<<20)).Decode(&claudeResp); err != nil {
		return nil, err
	}

	content := ""
	if len(claudeResp.Content) > 0 {
		content = claudeResp.Content[0].Text
	}

	return &ChatResponse{
		ID:      claudeResp.ID,
		Model:   claudeResp.Model,
		Content: content,
		Usage: Usage{
			PromptTokens:     claudeResp.Usage.InputTokens,
			CompletionTokens: claudeResp.Usage.OutputTokens,
			TotalTokens:      claudeResp.Usage.InputTokens + claudeResp.Usage.OutputTokens,
		},
	}, nil
}

// Stream sends a streaming chat request and parses Anthropic SSE events.
func (p *ClaudeProvider) Stream(ctx context.Context, req *ChatRequest) (<-chan ChatChunk, error) {
	claudeReq := p.buildRequest(req, true)
	body, err := json.Marshal(claudeReq)
	if err != nil {
		return nil, err
	}

	httpReq, err := p.newHTTPRequest(ctx, body)
	if err != nil {
		return nil, err
	}
	httpReq.Header.Set("Accept", "text/event-stream")

	resp, err := p.client.Do(httpReq)
	if err != nil {
		return nil, err
	}

	if resp.StatusCode != http.StatusOK {
		resp.Body.Close()
		return nil, fmt.Errorf("Claude API error: status %d", resp.StatusCode)
	}

	ch := make(chan ChatChunk, 100)

	go func() {
		defer close(ch)
		defer resp.Body.Close()

		scanner := bufio.NewScanner(resp.Body)
		scanner.Buffer(make([]byte, 0, 64*1024), 1024*1024)
		for scanner.Scan() {
			line := strings.TrimSpace(scanner.Text())
			if !strings.HasPrefix(line, "data:") {
				continue
			}
			data := strings.TrimSpace(strings.TrimPrefix(line, "data:"))
			if data == "" {
				continue
			}

			var event struct {
				Type  string `json:"type"`
				Delta struct {
					Type string `json:"type"`
					Text string `json:"text"`
				} `json:"delta"`
				Error struct {
					Message string `json:"message"`
				} `json:"error"`
			}
			if err := json.Unmarshal([]byte(data), &event); err != nil {
				continue
			}

			switch event.Type {
			case "content_block_delta":
				if event.Delta.Text == "" {
					continue
				}
				select {
				case ch <- ChatChunk{Content: event.Delta.Text}:
				case <-ctx.Done():
					return
				}
			case "message_stop":
				select {
				case ch <- ChatChunk{Done: true}:
				case <-ctx.Done():
				}
				return
			case "error":
				select {
				case ch <- ChatChunk{Content: "", Done: true}:
				case <-ctx.Done():
				}
				return
			}
		}
	}()

	return ch, nil
}

// IsAvailable checks if the API key is configured
func (p *ClaudeProvider) IsAvailable(ctx context.Context) bool {
	return p.apiKey != ""
}

// Name returns the provider name
func (p *ClaudeProvider) Name() string {
	return "claude"
}
