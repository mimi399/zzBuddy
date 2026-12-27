package handler

import (
	"log"
	"strings"

	"github.com/ccbuddy/server/pkg/llm"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/gin-gonic/gin"
)

// LLMHandler handles LLM proxy endpoints
type LLMHandler struct {
	gateway *llm.Gateway
}

// NewLLMHandler creates a new LLM handler
func NewLLMHandler(gateway *llm.Gateway) *LLMHandler {
	return &LLMHandler{gateway: gateway}
}

// ChatRequest represents an LLM chat request
type LLMChatRequest struct {
	Provider    string        `json:"provider"`
	Model       string        `json:"model"`
	Messages    []llm.Message `json:"messages"`
	Temperature float64       `json:"temperature,omitempty"`
	MaxTokens   int           `json:"max_tokens,omitempty"`
}

// Chat proxies an LLM chat request
func (h *LLMHandler) Chat(c *gin.Context) {
	var req LLMChatRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		utils.BadRequest(c, err.Error())
		return
	}
	if len(req.Messages) == 0 || len(req.Messages) > 50 {
		utils.BadRequest(c, "messages must contain 1-50 entries")
		return
	}
	if len(req.Provider) > 128 || len(req.Model) > 256 || req.MaxTokens < 0 || req.MaxTokens > 32768 || req.Temperature < 0 || req.Temperature > 2 {
		utils.BadRequest(c, "Invalid model or generation parameters")
		return
	}
	for _, m := range req.Messages {
		if len(m.Content) > 32000 || strings.TrimSpace(m.Content) == "" {
			utils.BadRequest(c, "invalid message content")
			return
		}
		if m.Role != "system" && m.Role != "user" && m.Role != "assistant" {
			utils.BadRequest(c, "invalid message role")
			return
		}
	}

	chatReq := &llm.ChatRequest{
		Model:       req.Model,
		Messages:    req.Messages,
		Temperature: req.Temperature,
		MaxTokens:   req.MaxTokens,
		Stream:      false,
	}

	resp, err := h.gateway.Chat(c.Request.Context(), req.Provider, chatReq)
	if err != nil {
		// Log upstream detail server-side, don't leak keys/provider internals to clients.
		log.Printf("LLM request failed (provider=%q): %.512q", req.Provider, err.Error())
		utils.ErrorResponse(c, 502, "LLM request failed")
		return
	}

	utils.SuccessResponse(c, resp)
}

// GetProviders returns available LLM providers
func (h *LLMHandler) GetProviders(c *gin.Context) {
	providers := h.gateway.GetAvailableProviders(c.Request.Context())
	utils.SuccessResponse(c, gin.H{
		"providers": providers,
	})
}
