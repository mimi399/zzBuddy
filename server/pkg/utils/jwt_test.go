package utils

import (
	"errors"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"
)

func TestSessionClaims(t *testing.T) {
	const key = "test-only"
	m := NewJWTManager(key, 1)
	id := uuid.NewString()
	token, exp, err := m.GenerateToken(id, "user", "user@example.org")
	if err != nil {
		t.Fatal(err)
	}
	claims, err := m.ValidateToken(token)
	if err != nil || claims.UserID != id || claims.ExpiresAt.Unix() != exp {
		t.Fatalf("session did not round-trip: %v", err)
	}
	for _, tt := range []struct {
		name   string
		change func(*Claims)
		want   error
	}{
		{"missing expiry", func(c *Claims) { c.ExpiresAt = nil }, ErrInvalidToken},
		{"expired", func(c *Claims) { c.ExpiresAt = jwt.NewNumericDate(time.Now().Add(-time.Hour)) }, ErrExpiredToken},
		{"missing user", func(c *Claims) { c.UserID = "" }, ErrInvalidToken},
		{"missing issuer", func(c *Claims) { c.Issuer = "" }, ErrInvalidToken},
	} {
		t.Run(tt.name, func(t *testing.T) {
			c := *claims
			tt.change(&c)
			s, err := jwt.NewWithClaims(jwt.SigningMethodHS256, &c).SignedString([]byte(key))
			if err != nil {
				t.Fatal(err)
			}
			if _, err := m.ValidateToken(s); !errors.Is(err, tt.want) {
				t.Fatalf("got %v, want %v", err, tt.want)
			}
		})
	}
}
