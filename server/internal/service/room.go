package service

import (
	"context"
	"database/sql"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/google/uuid"
)

// RoomService handles room logic
type RoomService struct {
	roomRepo   *postgres.RoomRepository
	memberRepo *postgres.RoomMemberRepository
}

// NewRoomService creates a new room service
func NewRoomService(roomRepo *postgres.RoomRepository, memberRepo *postgres.RoomMemberRepository) *RoomService {
	return &RoomService{
		roomRepo:   roomRepo,
		memberRepo: memberRepo,
	}
}

// GetPublicRooms returns public rooms
func (s *RoomService) GetPublicRooms(ctx context.Context) ([]*model.Room, error) {
	return s.roomRepo.GetPublicRooms(ctx)
}

// GetByID hides private room details until the requester is a member.
func (s *RoomService) GetByID(ctx context.Context, userID, id uuid.UUID) (*model.Room, error) {
	room, err := s.roomRepo.GetByID(ctx, id)
	if err != nil {
		return nil, err
	}
	if !room.IsPublic && room.OwnerID != userID {
		member, err := s.memberRepo.IsMember(ctx, id, userID)
		if err != nil {
			return nil, err
		}
		if !member {
			return nil, sql.ErrNoRows
		}
	}
	return room, nil
}

// Create creates a new room
func (s *RoomService) Create(ctx context.Context, room *model.Room) error {
	return s.roomRepo.Create(ctx, room)
}

// Join adds a user to a room
func (s *RoomService) Join(ctx context.Context, userID, roomID uuid.UUID, password string) error {
	room, member, err := s.roomRepo.GetJoinInfo(ctx, roomID, userID)
	if err != nil || member {
		return err
	}
	// Previously created private rooms without a password are owner-only.
	if room.OwnerID != userID {
		if !room.IsPublic && room.PasswordHash == "" {
			return ErrNotAllowed
		}
		if room.PasswordHash != "" && (password == "" || !utils.CheckPassword(password, room.PasswordHash)) {
			return ErrInvalidPassword
		}
	}
	admitted, err := s.memberRepo.AddIfSpace(ctx, roomID, userID)
	if err != nil {
		return err
	}
	if !admitted {
		return ErrRoomFull
	}
	return nil
}

// Leave removes a user from a room
func (s *RoomService) Leave(ctx context.Context, userID, roomID uuid.UUID) error {
	return s.memberRepo.DeleteByRoomAndUser(ctx, roomID, userID)
}

// Delete deletes a room (owner only)
func (s *RoomService) Delete(ctx context.Context, userID, roomID uuid.UUID) error {
	room, err := s.roomRepo.GetByID(ctx, roomID)
	if err != nil {
		return err
	}

	if room.OwnerID != userID {
		return ErrNotOwner
	}

	return s.roomRepo.Delete(ctx, roomID)
}
