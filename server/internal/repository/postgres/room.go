package postgres

import (
	"context"
	"database/sql"

	"github.com/ccbuddy/server/internal/model"
	"github.com/google/uuid"
)

// RoomRepository handles room database operations
type RoomRepository struct {
	db *DB
}

func NewRoomRepository(db *DB) *RoomRepository {
	return &RoomRepository{db: db}
}

// Create registers the owner as the first member in the same statement.
func (r *RoomRepository) Create(ctx context.Context, room *model.Room) error {
	query := `
		WITH created AS (
			INSERT INTO rooms (id, owner_id, name, description, password_hash, max_members, is_public, created_at)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
			RETURNING id, owner_id
		)
		INSERT INTO room_members (room_id, user_id)
		SELECT id, owner_id FROM created
	`
	_, err := r.db.ExecContext(ctx, query, room.ID, room.OwnerID, room.Name, room.Description,
		room.PasswordHash, room.MaxMembers, room.IsPublic, room.CreatedAt)
	if err == nil {
		room.HasPassword = room.PasswordHash != ""
		room.MemberCount = 1
	}
	return err
}

const roomDetails = `
	SELECT id, owner_id, name, COALESCE(description, ''), COALESCE(password_hash, '') <> '',
	       max_members, is_public, created_at,
	       (SELECT COUNT(*) FROM room_members WHERE room_id = rooms.id)
	FROM rooms`

func scanRoom(row interface{ Scan(...any) error }) (*model.Room, error) {
	room := &model.Room{}
	err := row.Scan(&room.ID, &room.OwnerID, &room.Name, &room.Description,
		&room.HasPassword, &room.MaxMembers, &room.IsPublic, &room.CreatedAt, &room.MemberCount)
	return room, err
}

func (r *RoomRepository) GetByID(ctx context.Context, id uuid.UUID) (*model.Room, error) {
	return scanRoom(r.db.QueryRowContext(ctx, roomDetails+" WHERE id = $1", id))
}

// GetJoinInfo avoids loading all the room details for a membership check.
func (r *RoomRepository) GetJoinInfo(ctx context.Context, roomID, userID uuid.UUID) (*model.Room, bool, error) {
	query := `
		SELECT owner_id, is_public, COALESCE(password_hash, ''),
		       EXISTS(SELECT 1 FROM room_members WHERE room_id = $1 AND user_id = $2)
		FROM rooms WHERE id = $1`
	room := &model.Room{}
	var member bool
	err := r.db.QueryRowContext(ctx, query, roomID, userID).Scan(
		&room.OwnerID, &room.IsPublic, &room.PasswordHash, &member)
	return room, member, err
}

func (r *RoomRepository) GetPublicRooms(ctx context.Context) ([]*model.Room, error) {
	query := roomDetails + " WHERE is_public = true ORDER BY created_at DESC, id"
	rows, err := r.db.QueryContext(ctx, query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	rooms := make([]*model.Room, 0)
	for rows.Next() {
		room, err := scanRoom(rows)
		if err != nil {
			return nil, err
		}
		rooms = append(rooms, room)
	}
	return rooms, rows.Err()
}

func (r *RoomRepository) Delete(ctx context.Context, id uuid.UUID) error {
	query := "DELETE FROM rooms WHERE id = $1"
	_, err := r.db.ExecContext(ctx, query, id)
	return err
}

type RoomMemberRepository struct {
	db *DB
}

func NewRoomMemberRepository(db *DB) *RoomMemberRepository {
	return &RoomMemberRepository{db: db}
}

// AddIfSpace serializes admissions per room. Under READ COMMITTED the count
// must run after acquiring the row lock to see the previous join's commit.
func (r *RoomMemberRepository) AddIfSpace(ctx context.Context, roomID, userID uuid.UUID) (bool, error) {
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	var capacity int
	if err := tx.QueryRowContext(ctx,
		"SELECT COALESCE(max_members, 20) FROM rooms WHERE id = $1 FOR UPDATE", roomID,
	).Scan(&capacity); err != nil {
		return false, err
	}
	if capacity <= 0 {
		capacity = 20
	}
	var count int
	var member bool
	if err := tx.QueryRowContext(ctx, `
		SELECT COUNT(*), COUNT(*) FILTER (WHERE user_id = $2) > 0
		FROM room_members WHERE room_id = $1`, roomID, userID,
	).Scan(&count, &member); err != nil {
		return false, err
	}
	if member || count >= capacity {
		return member, nil
	}
	if _, err := tx.ExecContext(ctx, "INSERT INTO room_members (room_id, user_id) VALUES ($1, $2)",
		roomID, userID); err != nil {
		return false, err
	}
	return true, tx.Commit()
}

// MemberIDs returns the membership snapshot used for one WebSocket event.
func (r *RoomMemberRepository) MemberIDs(ctx context.Context, roomID uuid.UUID) (map[string]struct{}, error) {
	query := "SELECT user_id::text FROM room_members WHERE room_id = $1"
	rows, err := r.db.QueryContext(ctx, query, roomID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	members := make(map[string]struct{})
	for rows.Next() {
		var userID string
		if err := rows.Scan(&userID); err != nil {
			return nil, err
		}
		members[userID] = struct{}{}
	}
	return members, rows.Err()
}

func (r *RoomMemberRepository) DeleteByRoomAndUser(ctx context.Context, roomID, userID uuid.UUID) error {
	query := "DELETE FROM room_members WHERE room_id = $1 AND user_id = $2"
	_, err := r.db.ExecContext(ctx, query, roomID, userID)
	return err
}

func (r *RoomMemberRepository) IsMember(ctx context.Context, roomID, userID uuid.UUID) (bool, error) {
	query := "SELECT EXISTS(SELECT 1 FROM room_members WHERE room_id = $1 AND user_id = $2)"
	var exists bool
	err := r.db.QueryRowContext(ctx, query, roomID, userID).Scan(&exists)
	return exists, err
}
