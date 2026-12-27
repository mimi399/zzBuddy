package model

// PetPublic represents public pet info visible in plaza
type PetPublic struct {
	ID        string  `json:"id"`
	Name      string  `json:"name"`
	Species   string  `json:"species"`
	ImageURL  string  `json:"image_url"`
	Level     int     `json:"level"`
	OwnerID   string  `json:"owner_id"`
	OwnerName string  `json:"owner_name"`
	Status    string  `json:"status"` // online, away, offline
	PositionX float64 `json:"position_x"`
	PositionY float64 `json:"position_y"`
}

// PetAction represents a pet action in plaza/room
type PetAction struct {
	PetID    string      `json:"pet_id"`
	Action   string      `json:"action"` // wave, jump, dance, gift, etc.
	TargetID string      `json:"target_id,omitempty"`
	Data     interface{} `json:"data,omitempty"`
}

// CreateRoomRequest represents a room creation request
type CreateRoomRequest struct {
	Name        string `json:"name" binding:"required,min=1,max=100"`
	Description string `json:"description"`
	Password    string `json:"password"` // Optional
	MaxMembers  int    `json:"max_members"`
	IsPublic    bool   `json:"is_public"`
}

// JoinRoomRequest represents a join room request
type JoinRoomRequest struct {
	RoomID   string `json:"room_id" binding:"required"`
	Password string `json:"password"`
}

// FriendRequest represents a friend request
type FriendRequest struct {
	TargetUsername string `json:"target_username" binding:"required"`
}

// ChatMessage represents a chat message
type ChatMessage struct {
	Content  string `json:"content" binding:"required,max=1000"`
	Type     string `json:"type"`                // plaza, room, private
	TargetID string `json:"target_id,omitempty"` // For private chat
}
