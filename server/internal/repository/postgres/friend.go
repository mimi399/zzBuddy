package postgres

import (
	"context"
	"database/sql"
	"errors"

	"github.com/ccbuddy/server/internal/model"
	"github.com/google/uuid"
)

// FriendRepository handles friend database operations
type FriendRepository struct {
	db *DB
}

// NewFriendRepository creates a new friend repository
func NewFriendRepository(db *DB) *FriendRepository {
	return &FriendRepository{db: db}
}

// CreatePending serializes both directions of a friendship on the same user
// row. The existing unique constraint covers only the ordered pair.
func (r *FriendRepository) CreatePending(ctx context.Context, from, to uuid.UUID) (existing string, err error) {
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx, `
        SELECT id FROM users WHERE id = LEAST($1::uuid, $2::uuid) FOR NO KEY UPDATE`, from, to); err != nil {
		return "", err
	}
	err = tx.QueryRowContext(ctx, `
        SELECT status FROM friendships
        WHERE (user_id = $1 AND friend_id = $2) OR (user_id = $2 AND friend_id = $1)
        LIMIT 1`, from, to).Scan(&existing)
	if !errors.Is(err, sql.ErrNoRows) {
		return existing, err
	}
	if _, err := tx.ExecContext(ctx, `
        INSERT INTO friendships(user_id,friend_id,status) VALUES($1,$2,'pending')`, from, to); err != nil {
		return "", err
	}
	return "", tx.Commit()
}

// GetByID gets a friendship by ID
func (r *FriendRepository) GetByID(ctx context.Context, id uuid.UUID) (*model.Friendship, error) {
	query := `
		SELECT id, user_id, friend_id, status, created_at
		FROM friendships WHERE id = $1
	`
	friendship := &model.Friendship{}
	err := r.db.QueryRowContext(ctx, query, id).Scan(
		&friendship.ID,
		&friendship.UserID,
		&friendship.FriendID,
		&friendship.Status,
		&friendship.CreatedAt,
	)
	if err != nil {
		return nil, err
	}
	return friendship, nil
}

// GetFriendsByUserID gets all friends for a user
func (r *FriendRepository) GetFriendsByUserID(ctx context.Context, userID uuid.UUID) ([]*model.Friendship, error) {
	query := `
		SELECT id, user_id, friend_id, status, created_at
		FROM friendships WHERE user_id = $1 AND status = 'accepted'
		UNION ALL
		SELECT id, friend_id as user_id, user_id as friend_id, status, created_at
		FROM friendships WHERE friend_id = $1 AND status = 'accepted'
	`
	rows, err := r.db.QueryContext(ctx, query, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	friendships := make([]*model.Friendship, 0)
	for rows.Next() {
		f := &model.Friendship{}
		if err := rows.Scan(&f.ID, &f.UserID, &f.FriendID, &f.Status, &f.CreatedAt); err != nil {
			return nil, err
		}
		friendships = append(friendships, f)
	}
	return friendships, rows.Err()
}

// GetPendingByUserID gets pending friend requests for a user
func (r *FriendRepository) GetPendingByUserID(ctx context.Context, userID uuid.UUID) ([]*model.Friendship, error) {
	query := `
		SELECT id, user_id, friend_id, status, created_at
		FROM friendships WHERE friend_id = $1 AND status = 'pending'
	`
	rows, err := r.db.QueryContext(ctx, query, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	friendships := make([]*model.Friendship, 0)
	for rows.Next() {
		f := &model.Friendship{}
		if err := rows.Scan(&f.ID, &f.UserID, &f.FriendID, &f.Status, &f.CreatedAt); err != nil {
			return nil, err
		}
		friendships = append(friendships, f)
	}
	return friendships, rows.Err()
}

func (r *FriendRepository) Accept(ctx context.Context, id, userID uuid.UUID) error {
	var updated uuid.UUID
	return r.db.QueryRowContext(ctx, `
        UPDATE friendships SET status = 'accepted'
        WHERE id = $1 AND friend_id = $2 AND status = 'pending'
        RETURNING id`, id, userID).Scan(&updated)
}

// DeleteByUserAndFriend deletes a friendship
func (r *FriendRepository) DeleteByUserAndFriend(ctx context.Context, userID, friendID uuid.UUID) error {
	query := `
		DELETE FROM friendships
		WHERE (user_id = $1 AND friend_id = $2) OR (user_id = $2 AND friend_id = $1)
	`
	_, err := r.db.ExecContext(ctx, query, userID, friendID)
	return err
}
