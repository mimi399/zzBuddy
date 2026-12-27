package redis

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/redis/go-redis/v9"
)

// Client wraps Redis client
type Client struct {
	*redis.Client
}

// NewClient creates a new Redis client
func NewClient(host string, port int, password string, db int) (*Client, error) {
	client := redis.NewClient(&redis.Options{
		Addr:     fmt.Sprintf("%s:%d", host, port),
		Password: password,
		DB:       db,
	})

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	if err := client.Ping(ctx).Err(); err != nil {
		return nil, err
	}

	return &Client{client}, nil
}

// SetJSON sets a JSON value with expiration
func (c *Client) SetJSON(ctx context.Context, key string, value interface{}, expiration time.Duration) error {
	data, err := json.Marshal(value)
	if err != nil {
		return err
	}
	return c.Set(ctx, key, data, expiration).Err()
}

// GetJSON gets a JSON value
func (c *Client) GetJSON(ctx context.Context, key string, dest interface{}) error {
	data, err := c.Get(ctx, key).Bytes()
	if err != nil {
		return err
	}
	return json.Unmarshal(data, dest)
}

// SessionStore handles session storage
type SessionStore struct {
	client *Client
}

// NewSessionStore creates a new session store
func NewSessionStore(client *Client) *SessionStore {
	return &SessionStore{client: client}
}

// SetUserOnline sets a user as online
func (s *SessionStore) SetUserOnline(ctx context.Context, userID string, ttl time.Duration) error {
	return s.client.Set(ctx, "online:"+userID, "1", ttl).Err()
}

// SetUserOffline sets a user as offline
func (s *SessionStore) SetUserOffline(ctx context.Context, userID string) error {
	return s.client.Del(ctx, "online:"+userID).Err()
}

// IsUserOnline checks if a user is online
func (s *SessionStore) IsUserOnline(ctx context.Context, userID string) (bool, error) {
	val, err := s.client.Get(ctx, "online:"+userID).Result()
	if err == redis.Nil {
		return false, nil
	}
	return val == "1", err
}
