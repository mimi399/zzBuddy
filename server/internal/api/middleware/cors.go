package middleware

import (
	"os"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
)

// CORS middleware. Allowed origins can be configured with a comma-separated
// CORS_ALLOWED_ORIGINS env var; "*" (default) allows any origin without
// credentials, which is safe because auth uses Bearer tokens, not cookies.
type OriginPolicy map[string]struct{}

func AllowedOrigins() OriginPolicy {
	var allowed OriginPolicy
	if raw := strings.TrimSpace(os.Getenv("CORS_ALLOWED_ORIGINS")); raw != "" && raw != "*" {
		allowed = make(OriginPolicy)
		for _, origin := range strings.Split(raw, ",") {
			if o := strings.TrimSpace(origin); o != "" {
				allowed[o] = struct{}{}
			}
		}
	}
	return allowed
}

func (allowed OriginPolicy) Allows(origin string) bool {
	_, ok := allowed[origin]
	return allowed == nil || ok
}

func (allowed OriginPolicy) CORS() gin.HandlerFunc {
	return func(c *gin.Context) {
		origin := c.GetHeader("Origin")
		if allowed == nil {
			c.Writer.Header().Set("Access-Control-Allow-Origin", "*")
		} else {
			c.Writer.Header().Add("Vary", "Origin")
			if allowed.Allows(origin) {
				c.Writer.Header().Set("Access-Control-Allow-Origin", origin)
				c.Writer.Header().Set("Access-Control-Allow-Credentials", "true")
			}
		}
		c.Writer.Header().Set("Access-Control-Allow-Headers", "Content-Type, Content-Length, Accept-Encoding, X-CSRF-Token, Authorization, accept, origin, Cache-Control, X-Requested-With")
		c.Writer.Header().Set("Access-Control-Allow-Methods", "POST, OPTIONS, GET, PUT, DELETE, PATCH")

		if c.Request.Method == "OPTIONS" {
			c.AbortWithStatus(204)
			return
		}

		c.Next()
	}
}

// RateLimiter limits requests per IP using a sliding window.
type RateLimiter struct {
	requests    map[string][]time.Time
	limit       int
	window      time.Duration
	mu          sync.Mutex
	lastCleanup time.Time
}

// NewRateLimiter creates a new rate limiter. limit is the max requests allowed
// per window (in seconds) for each client IP.
func NewRateLimiter(limit, windowSeconds int) *RateLimiter {
	return &RateLimiter{
		requests:    make(map[string][]time.Time),
		limit:       limit,
		window:      time.Duration(windowSeconds) * time.Second,
		lastCleanup: time.Now(),
	}
}

// Middleware returns the rate limiting middleware.
func (rl *RateLimiter) Middleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		ip := c.ClientIP()
		now := time.Now()

		rl.mu.Lock()
		if now.Sub(rl.lastCleanup) >= rl.window {
			for key, times := range rl.requests {
				valid := times[:0]
				for _, t := range times {
					if now.Sub(t) < rl.window {
						valid = append(valid, t)
					}
				}
				if len(valid) == 0 {
					delete(rl.requests, key)
				} else {
					rl.requests[key] = valid
				}
			}
			rl.lastCleanup = now
		}

		reqs := rl.requests[ip]
		valid := reqs[:0]
		for _, t := range reqs {
			if now.Sub(t) < rl.window {
				valid = append(valid, t)
			}
		}
		if len(valid) >= rl.limit {
			rl.requests[ip] = valid
			rl.mu.Unlock()
			c.JSON(429, gin.H{
				"success": false,
				"error":   "Too many requests",
			})
			c.Abort()
			return
		}
		rl.requests[ip] = append(valid, now)
		rl.mu.Unlock()

		c.Next()
	}
}
