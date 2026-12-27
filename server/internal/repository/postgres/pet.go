package postgres

import (
	"context"
	"database/sql"
	"encoding/json"

	"github.com/ccbuddy/server/internal/model"
	"github.com/google/uuid"
	"github.com/lib/pq"
)

type PetRepository struct {
	db *DB
}

func NewPetRepository(db *DB) *PetRepository {
	return &PetRepository{db: db}
}

const petColumns = `id, user_id, name, species, image_url, personality, stats, appearance, memory, level, experience, created_at, updated_at`

// Create relies on the unique user_id constraint, including concurrent requests.
func (r *PetRepository) Create(ctx context.Context, pet *model.Pet) (bool, error) {
	data, err := json.Marshal(pet)
	if err != nil {
		return false, err
	}
	result, err := r.db.ExecContext(ctx, `
        INSERT INTO pets (`+petColumns+`)
        SELECT `+petColumns+` FROM jsonb_populate_record(NULL::pets, $1::jsonb)
        ON CONFLICT (user_id) DO NOTHING`, data)
	if err != nil {
		return false, err
	}
	n, err := result.RowsAffected()
	return n == 1, err
}

func scanPet(row *sql.Row) (*model.Pet, error) {
	var pet model.Pet
	var personality, stats, appearance, memory []byte
	if err := row.Scan(&pet.ID, &pet.UserID, &pet.Name, &pet.Species, &pet.ImageURL,
		&personality, &stats, &appearance, &memory, &pet.Level, &pet.Experience,
		&pet.CreatedAt, &pet.UpdatedAt); err != nil {
		return nil, err
	}
	if err := json.Unmarshal(personality, &pet.Personality); err != nil {
		return nil, err
	}
	if err := json.Unmarshal(stats, &pet.Stats); err != nil {
		return nil, err
	}
	if err := json.Unmarshal(appearance, &pet.Appearance); err != nil {
		return nil, err
	}
	if err := json.Unmarshal(memory, &pet.Memory); err != nil {
		return nil, err
	}
	return &pet, nil
}

func (r *PetRepository) GetByID(ctx context.Context, id uuid.UUID) (*model.Pet, error) {
	return scanPet(r.db.QueryRowContext(ctx, `SELECT `+petColumns+` FROM pets WHERE id = $1`, id))
}

func (r *PetRepository) GetByUserID(ctx context.Context, userID uuid.UUID) (*model.Pet, error) {
	return scanPet(r.db.QueryRowContext(ctx, `SELECT `+petColumns+` FROM pets WHERE user_id = $1`, userID))
}

// Update applies only supplied fields to the current row. Concurrent uploads and
// profile edits cannot overwrite one another with a previously loaded snapshot.
func (r *PetRepository) Update(ctx context.Context, userID uuid.UUID, patch model.PetSync) (*model.Pet, error) {
	data, err := json.Marshal(patch)
	if err != nil {
		return nil, err
	}
	return scanPet(r.db.QueryRowContext(ctx, `
        UPDATE pets SET
            name = COALESCE(patch->>'name', name),
            species = COALESCE(patch->>'species', species),
            personality = COALESCE(patch->'personality', personality),
            stats = stats || COALESCE(patch->'stats', '{}'::jsonb),
            appearance = COALESCE(patch->'appearance', appearance),
            memory = COALESCE(patch->'memory', memory),
            level = COALESCE((patch->>'level')::integer, level),
            experience = COALESCE((patch->>'experience')::integer, experience),
            updated_at = NOW()
        FROM (SELECT $2::jsonb AS patch) AS input
        WHERE user_id = $1 RETURNING `+petColumns, userID, data))
}

func (r *PetRepository) SetImage(ctx context.Context, userID uuid.UUID, url string) (*model.Pet, error) {
	return scanPet(r.db.QueryRowContext(ctx, `
        UPDATE pets SET image_url = $2, updated_at = NOW()
        WHERE user_id = $1 RETURNING `+petColumns, userID, url))
}

func (r *PetRepository) GetPublicByOwners(ctx context.Context, owners []string) ([]*model.PetPublic, error) {
	pets := make([]*model.PetPublic, 0, len(owners))
	if len(owners) == 0 {
		return pets, nil
	}
	rows, err := r.db.QueryContext(ctx, `
        SELECT p.id, p.name, p.species, p.image_url, p.level, u.id, u.username
        FROM pets p JOIN users u ON u.id = p.user_id
        WHERE p.user_id = ANY($1::uuid[]) ORDER BY p.id`, pq.Array(owners))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		pet := &model.PetPublic{Status: "online"}
		if err := rows.Scan(&pet.ID, &pet.Name, &pet.Species, &pet.ImageURL, &pet.Level, &pet.OwnerID, &pet.OwnerName); err != nil {
			return nil, err
		}
		pets = append(pets, pet)
	}
	return pets, rows.Err()
}
