package service

import (
	"context"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/repository/postgres"
)

// PlazaService handles plaza logic
type PlazaService struct {
	messageRepo *postgres.MessageRepository
	petRepo     *postgres.PetRepository
	presence    PlazaPresence
}

type PlazaPresence interface {
	PlazaUserIDs() []string
}

// NewPlazaService creates a new plaza service
func NewPlazaService(messageRepo *postgres.MessageRepository, petRepo *postgres.PetRepository, presence PlazaPresence) *PlazaService {
	return &PlazaService{messageRepo: messageRepo, petRepo: petRepo, presence: presence}
}

// GetOnlinePets returns pets currently in plaza (online)
func (s *PlazaService) GetOnlinePets(ctx context.Context) ([]*model.PetPublic, error) {
	return s.petRepo.GetPublicByOwners(ctx, s.presence.PlazaUserIDs())
}

// GetRecentMessages returns recent plaza messages
func (s *PlazaService) GetRecentMessages(ctx context.Context, limit int) ([]*model.Message, error) {
	return s.messageRepo.GetRecentPlazaMessages(ctx, limit)
}
