package service

import (
	"context"
	"database/sql"
	"errors"
	"strings"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/google/uuid"
)

var (
	ErrRoomFull        = errors.New("room is full")
	ErrInvalidPassword = errors.New("invalid password")
	ErrNotOwner        = errors.New("not room owner")
	ErrNotAllowed      = errors.New("not allowed")
	ErrAlreadyFriends  = errors.New("already friends")
	ErrRequestPending  = errors.New("friend request already pending")
	ErrRequestClosed   = errors.New("friend request is no longer pending")
	ErrCannotAddSelf   = errors.New("cannot add yourself as friend")
)

// FriendService handles friend logic
type FriendService struct {
	friendRepo *postgres.FriendRepository
	userRepo   *postgres.UserRepository
}

// NewFriendService creates a new friend service
func NewFriendService(friendRepo *postgres.FriendRepository, userRepo *postgres.UserRepository) *FriendService {
	return &FriendService{
		friendRepo: friendRepo,
		userRepo:   userRepo,
	}
}

// GetFriends returns user's friends
func (s *FriendService) GetFriends(ctx context.Context, userID uuid.UUID) ([]*model.Friendship, error) {
	return s.friendRepo.GetFriendsByUserID(ctx, userID)
}

// SendRequest sends a friend request
func (s *FriendService) SendRequest(ctx context.Context, userID uuid.UUID, targetUsername string) error {
	target, err := s.userRepo.GetByUsername(ctx, strings.TrimSpace(targetUsername))
	if errors.Is(err, sql.ErrNoRows) {
		return ErrUserNotFound
	}
	if err != nil {
		return err
	}
	if target.ID == userID {
		return ErrCannotAddSelf
	}
	existing, err := s.friendRepo.CreatePending(ctx, userID, target.ID)
	if err != nil {
		return err
	}
	switch existing {
	case "":
		return nil
	case "accepted":
		return ErrAlreadyFriends
	default:
		return ErrRequestPending
	}
}

// AcceptRequest accepts a friend request
func (s *FriendService) AcceptRequest(ctx context.Context, userID, requestID uuid.UUID) error {
	request, err := s.friendRepo.GetByID(ctx, requestID)
	if err != nil {
		return err
	}

	// Verify request is pending and is for this user
	if request.FriendID != userID {
		return ErrNotAllowed
	}
	if request.Status != "pending" {
		return ErrRequestClosed
	}
	return s.friendRepo.Accept(ctx, requestID, userID)
}

// RemoveFriend removes a friend
func (s *FriendService) RemoveFriend(ctx context.Context, userID, friendID uuid.UUID) error {
	return s.friendRepo.DeleteByUserAndFriend(ctx, userID, friendID)
}

// GetPendingRequests returns pending friend requests
func (s *FriendService) GetPendingRequests(ctx context.Context, userID uuid.UUID) ([]*model.Friendship, error) {
	return s.friendRepo.GetPendingByUserID(ctx, userID)
}
