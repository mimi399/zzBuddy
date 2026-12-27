package service

import (
	"context"
	"errors"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/google/uuid"
)

// PetService handles pet logic
type PetService struct {
	petRepo *postgres.PetRepository
}

// NewPetService creates a new pet service
func NewPetService(petRepo *postgres.PetRepository) *PetService {
	return &PetService{petRepo: petRepo}
}

// GetByUserID gets a pet by user ID
func (s *PetService) GetByUserID(ctx context.Context, userID uuid.UUID) (*model.Pet, error) {
	return s.petRepo.GetByUserID(ctx, userID)
}

// GetByID gets a pet by ID
func (s *PetService) GetByID(ctx context.Context, id uuid.UUID) (*model.Pet, error) {
	return s.petRepo.GetByID(ctx, id)
}

var ErrPetAlreadyExists = errors.New("user already has a pet")

func validPetField(s string) bool {
	return utf8.RuneCountInString(s) <= 50 && !strings.ContainsRune(s, 0)
}

func (s *PetService) Update(ctx context.Context, userID uuid.UUID, patch model.PetSync) (*model.Pet, error) {
	patch.Name = strings.TrimSpace(patch.Name)
	patch.Species = strings.TrimSpace(patch.Species)
	if !validPetField(patch.Name) || !validPetField(patch.Species) ||
		(patch.Level != nil && *patch.Level < 1) || (patch.Experience != nil && *patch.Experience < 0) {
		return nil, ErrInvalidInput
	}
	return s.petRepo.Update(ctx, userID, patch)
}

func (s *PetService) SetImage(ctx context.Context, userID uuid.UUID, url string) (*model.Pet, error) {
	return s.petRepo.SetImage(ctx, userID, url)
}

// Create creates a new pet with default values
func (s *PetService) Create(ctx context.Context, userID uuid.UUID, name, species string) (*model.Pet, error) {
	name = strings.TrimSpace(name)
	species = strings.TrimSpace(species)
	if name == "" || species == "" || !validPetField(name) || !validPetField(species) {
		return nil, ErrInvalidInput
	}
	now := time.Now()
	pet := &model.Pet{
		ID:      uuid.New(),
		UserID:  userID,
		Name:    name,
		Species: species,
		Personality: map[string]interface{}{
			"traits": []string{"friendly", "curious"},
		},
		Stats: map[string]int{
			"hunger":    100,
			"happiness": 100,
			"energy":    100,
			"loyalty":   50,
		},
		Appearance: map[string]interface{}{
			"color":       "default",
			"accessories": []string{},
		},
		Memory:     []model.MemoryEntry{},
		Level:      1,
		Experience: 0,
		CreatedAt:  now,
		UpdatedAt:  now,
	}

	created, err := s.petRepo.Create(ctx, pet)
	if err != nil {
		return nil, err
	}
	if !created {
		return nil, ErrPetAlreadyExists
	}

	return pet, nil
}
