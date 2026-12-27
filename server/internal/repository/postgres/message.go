package postgres

import (
	"context"
	"time"

	"github.com/ccbuddy/server/internal/model"
	"github.com/google/uuid"
)

// MessageRepository handles message database operations
type MessageRepository struct {
	db *DB
}

// NewMessageRepository creates a new message repository
func NewMessageRepository(db *DB) *MessageRepository {
	return &MessageRepository{db: db}
}

// Create creates a new message
func (r *MessageRepository) Create(ctx context.Context, message *model.Message) error {
	query := `
		INSERT INTO messages (id, sender_id, room_id, receiver_id, content, message_type, created_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7)
	`
	_, err := r.db.ExecContext(ctx, query,
		message.ID,
		message.SenderID,
		message.RoomID,
		message.ReceiverID,
		message.Content,
		message.MessageType,
		message.CreatedAt,
	)
	return err
}

// GetRecentPlazaMessages gets recent plaza messages (room_id is NULL)
func (r *MessageRepository) GetRecentPlazaMessages(ctx context.Context, limit int) ([]*model.Message, error) {
	query := `
		SELECT id, sender_id, room_id, receiver_id, content, message_type, created_at
		FROM messages WHERE room_id IS NULL AND receiver_id IS NULL
		ORDER BY created_at DESC LIMIT $1
	`
	rows, err := r.db.QueryContext(ctx, query, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	messages := make([]*model.Message, 0)
	for rows.Next() {
		m := &model.Message{}
		if err := rows.Scan(
			&m.ID,
			&m.SenderID,
			&m.RoomID,
			&m.ReceiverID,
			&m.Content,
			&m.MessageType,
			&m.CreatedAt,
		); err != nil {
			return nil, err
		}
		messages = append(messages, m)
	}
	return messages, rows.Err()
}

// GetRoomMessages gets messages for a room
func (r *MessageRepository) GetRoomMessages(ctx context.Context, roomID uuid.UUID, limit int) ([]*model.Message, error) {
	query := `
		SELECT id, sender_id, room_id, receiver_id, content, message_type, created_at
		FROM messages WHERE room_id = $1
		ORDER BY created_at DESC LIMIT $2
	`
	rows, err := r.db.QueryContext(ctx, query, roomID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	messages := make([]*model.Message, 0)
	for rows.Next() {
		m := &model.Message{}
		if err := rows.Scan(
			&m.ID,
			&m.SenderID,
			&m.RoomID,
			&m.ReceiverID,
			&m.Content,
			&m.MessageType,
			&m.CreatedAt,
		); err != nil {
			return nil, err
		}
		messages = append(messages, m)
	}
	return messages, rows.Err()
}

// GetPrivateMessages gets private messages between two users
func (r *MessageRepository) GetPrivateMessages(ctx context.Context, userID1, userID2 uuid.UUID, limit int) ([]*model.Message, error) {
	query := `
		SELECT id, sender_id, room_id, receiver_id, content, message_type, created_at
		FROM messages
		WHERE room_id IS NULL
			AND ((sender_id = $1 AND receiver_id = $2) OR (sender_id = $2 AND receiver_id = $1))
		ORDER BY created_at DESC LIMIT $3
	`
	rows, err := r.db.QueryContext(ctx, query, userID1, userID2, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	messages := make([]*model.Message, 0)
	for rows.Next() {
		m := &model.Message{}
		if err := rows.Scan(
			&m.ID,
			&m.SenderID,
			&m.RoomID,
			&m.ReceiverID,
			&m.Content,
			&m.MessageType,
			&m.CreatedAt,
		); err != nil {
			return nil, err
		}
		messages = append(messages, m)
	}
	return messages, rows.Err()
}

// SaveMessage saves a message with auto-generated ID and timestamp
func (r *MessageRepository) SaveMessage(ctx context.Context, senderID uuid.UUID, roomID, receiverID *uuid.UUID, content, msgType string) (*model.Message, error) {
	msg := &model.Message{
		ID:          uuid.New(),
		SenderID:    senderID,
		RoomID:      roomID,
		ReceiverID:  receiverID,
		Content:     content,
		MessageType: msgType,
		CreatedAt:   time.Now(),
	}

	if err := r.Create(ctx, msg); err != nil {
		return nil, err
	}

	return msg, nil
}
