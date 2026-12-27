package llm

import (
	"context"
	"fmt"
	"log"
	"sort"
	"sync"
)

// Gateway manages multiple LLM providers
type Gateway struct {
	providers       map[string]LLMProvider
	defaultProvider string
	mu              sync.RWMutex
}

// LLMConfig represents LLM configuration from config file
type LLMConfig struct {
	DefaultProvider string                    `yaml:"default_provider"`
	Providers       map[string]ProviderConfig `yaml:"providers"`
}

// ProviderConfig represents individual provider configuration
type ProviderConfig struct {
	Enabled      bool   `yaml:"enabled"`
	BaseURL      string `yaml:"base_url"`
	APIKey       string `yaml:"api_key"`
	DefaultModel string `yaml:"default_model"`
	Timeout      int    `yaml:"timeout"`
}

// NewGateway creates a new LLM gateway
func NewGateway(config LLMConfig) *Gateway {
	g := &Gateway{
		providers:       make(map[string]LLMProvider),
		defaultProvider: config.DefaultProvider,
	}

	for name, cfg := range config.Providers {
		if !cfg.Enabled {
			continue
		}
		timeout := cfg.Timeout
		if timeout <= 0 {
			timeout = 30
		}

		var provider LLMProvider
		switch name {
		case "ollama":
			provider = NewOllamaProvider(cfg.BaseURL, cfg.DefaultModel, timeout)
		case "claude":
			provider = NewClaudeProvider(cfg.BaseURL, cfg.APIKey, cfg.DefaultModel, timeout)
		default:
			// OpenAI-compatible provider
			provider = NewOpenAIProvider(name, cfg.BaseURL, cfg.APIKey, cfg.DefaultModel, timeout)
		}

		g.providers[name] = provider
		log.Printf("LLM provider '%s' registered", name)
	}

	// Fall back to a deterministic default if the configured one is missing.
	if _, ok := g.providers[g.defaultProvider]; !ok {
		names := g.providerNames()
		if len(names) > 0 {
			g.defaultProvider = names[0]
		}
	}

	return g
}

func (g *Gateway) providerNames() []string {
	names := make([]string, 0, len(g.providers))
	for name := range g.providers {
		names = append(names, name)
	}
	sort.Strings(names)
	return names
}

// resolve returns the provider for a request. Must be called with mu held.
func (g *Gateway) resolveLocked(providerName string) (LLMProvider, error) {
	if providerName == "" {
		providerName = g.defaultProvider
	}
	provider, ok := g.providers[providerName]
	if !ok {
		return nil, fmt.Errorf("provider '%s' not found", providerName)
	}
	return provider, nil
}

// Chat sends a chat request to the specified provider
func (g *Gateway) Chat(ctx context.Context, providerName string, req *ChatRequest) (*ChatResponse, error) {
	g.mu.RLock()
	provider, err := g.resolveLocked(providerName)
	g.mu.RUnlock()
	if err != nil {
		return nil, err
	}

	return provider.Chat(ctx, req)
}

// Stream sends a streaming chat request
func (g *Gateway) Stream(ctx context.Context, providerName string, req *ChatRequest) (<-chan ChatChunk, error) {
	g.mu.RLock()
	provider, err := g.resolveLocked(providerName)
	g.mu.RUnlock()
	if err != nil {
		return nil, err
	}

	return provider.Stream(ctx, req)
}

// GetProvider returns a provider by name
func (g *Gateway) GetProvider(name string) (LLMProvider, bool) {
	g.mu.RLock()
	defer g.mu.RUnlock()

	provider, ok := g.providers[name]
	return provider, ok
}

// GetProviders returns list of available provider names
func (g *Gateway) GetProviders() []string {
	g.mu.RLock()
	defer g.mu.RUnlock()

	return g.providerNames()
}

// GetAvailableProviders returns providers that are currently available.
// Network probes run concurrently and outside the lock.
func (g *Gateway) GetAvailableProviders(ctx context.Context) []string {
	g.mu.RLock()
	snapshot := make(map[string]LLMProvider, len(g.providers))
	for name, provider := range g.providers {
		snapshot[name] = provider
	}
	g.mu.RUnlock()

	var (
		wg        sync.WaitGroup
		mu        sync.Mutex
		available = make([]string, 0, len(snapshot))
	)
	for name, provider := range snapshot {
		wg.Add(1)
		go func(name string, provider LLMProvider) {
			defer wg.Done()
			if provider.IsAvailable(ctx) {
				mu.Lock()
				available = append(available, name)
				mu.Unlock()
			}
		}(name, provider)
	}
	wg.Wait()
	sort.Strings(available)
	return available
}

// SetDefaultProvider sets the default provider
func (g *Gateway) SetDefaultProvider(name string) error {
	g.mu.Lock()
	defer g.mu.Unlock()

	if _, ok := g.providers[name]; !ok {
		return fmt.Errorf("provider '%s' not found", name)
	}

	g.defaultProvider = name
	return nil
}
