package model

import (
	"time"

	"github.com/google/uuid"
)

// UserRole represents user role
type UserRole string

const (
	RoleUser  UserRole = "user"
	RoleAdmin UserRole = "admin"
)

// User represents a registered user
type User struct {
	ID           uuid.UUID `json:"id"`
	Username     string    `json:"username"`
	Email        string    `json:"email"`
	PasswordHash string    `json:"-"`
	Role         UserRole  `json:"role"`
	CreatedAt    time.Time `json:"created_at"`
	UpdatedAt    time.Time `json:"updated_at"`
}

// Pet represents a user's pet
type Pet struct {
	ID          uuid.UUID              `json:"id"`
	UserID      uuid.UUID              `json:"user_id"`
	Name        string                 `json:"name"`
	Species     string                 `json:"species"`
	ImageURL    string                 `json:"image_url"` // Custom pet image
	Personality map[string]interface{} `json:"personality"`
	Stats       map[string]int         `json:"stats"`
	Appearance  map[string]interface{} `json:"appearance"`
	Memory      []MemoryEntry          `json:"memory"`
	Level       int                    `json:"level"`
	Experience  int                    `json:"experience"`
	CreatedAt   time.Time              `json:"created_at"`
	UpdatedAt   time.Time              `json:"updated_at"`
}

// MemoryEntry represents a key memory for the pet
type MemoryEntry struct {
	Content    string    `json:"content"`
	Timestamp  time.Time `json:"timestamp"`
	Importance int       `json:"importance"`
}

// Room represents a chat room
type Room struct {
	ID           uuid.UUID `json:"id"`
	OwnerID      uuid.UUID `json:"owner_id"`
	Name         string    `json:"name"`
	Description  string    `json:"description"`
	PasswordHash string    `json:"-"` // Optional password
	HasPassword  bool      `json:"has_password"`
	MemberCount  int       `json:"member_count"`
	MaxMembers   int       `json:"max_members"`
	IsPublic     bool      `json:"is_public"`
	CreatedAt    time.Time `json:"created_at"`
}

// Friendship represents a friend relationship
type Friendship struct {
	ID        uuid.UUID `json:"id"`
	UserID    uuid.UUID `json:"user_id"`
	FriendID  uuid.UUID `json:"friend_id"`
	Status    string    `json:"status"` // pending, accepted, blocked
	CreatedAt time.Time `json:"created_at"`
}

// Message represents a chat message
type Message struct {
	ID          uuid.UUID  `json:"id"`
	SenderID    uuid.UUID  `json:"sender_id"`
	RoomID      *uuid.UUID `json:"room_id,omitempty"`
	ReceiverID  *uuid.UUID `json:"receiver_id,omitempty"`
	Content     string     `json:"content"`
	MessageType string     `json:"message_type"` // text, system, pet_action
	CreatedAt   time.Time  `json:"created_at"`
}

// RegisterRequest represents a registration request
type RegisterRequest struct {
	Username string `json:"username" binding:"required,min=3,max=50"`
	Email    string `json:"email" binding:"required,email"`
	Password string `json:"password" binding:"required,min=6"`
}

// LoginRequest represents a login request
type LoginRequest struct {
	Email    string `json:"email" binding:"required,email"`
	Password string `json:"password" binding:"required"`
}

// LoginResponse represents a login response
type LoginResponse struct {
	Token     string `json:"token"`
	ExpiresAt int64  `json:"expires_at"`
	User      *User  `json:"user"`
}

// PetUpdate only includes fields editable by the owner. IDs and image URLs
// never come from a profile edit or a sync request.
type PetUpdate struct {
	Name        string                  `json:"name,omitempty"`
	Species     string                  `json:"species,omitempty"`
	Personality *map[string]interface{} `json:"personality,omitempty"`
	Stats       *map[string]int         `json:"stats,omitempty"`
	Appearance  *map[string]interface{} `json:"appearance,omitempty"`
}

type PetSync struct {
	PetUpdate
	Memory     *[]MemoryEntry `json:"memory,omitempty"`
	Level      *int32         `json:"level,omitempty"`
	Experience *int32         `json:"experience,omitempty"`
}

type PetSyncRequest struct {
	Pet *PetSync `json:"pet" binding:"required"`
}
