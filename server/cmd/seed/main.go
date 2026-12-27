package main

import (
	"context"
	"database/sql"
	"errors"
	"log"
	"os"
	"strconv"
	"time"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/google/uuid"
	"github.com/joho/godotenv"
)

func main() {
	// Load .env file
	if err := godotenv.Load(); err != nil {
		log.Println("No .env file found")
	}

	// Get database config from environment
	host := getEnv("DB_HOST", "localhost")
	portStr := getEnv("DB_PORT", "5432")
	user := getEnv("DB_USER", "zzbuddy")
	password := os.Getenv("DB_PASSWORD")
	dbname := getEnv("DB_NAME", "zzbuddy")
	sslmode := getEnv("DB_SSLMODE", "disable")

	port, err := strconv.Atoi(portStr)
	if err != nil {
		log.Fatalf("Invalid DB_PORT: %v", err)
	}

	// Connect to database
	db, err := postgres.NewDB(host, port, user, password, dbname, sslmode)
	if err != nil {
		log.Fatalf("Failed to connect to database: %v", err)
	}
	defer db.Close()

	ctx := context.Background()
	userRepo := postgres.NewUserRepository(db)

	// Check if admin already exists
	existingAdmin, err := userRepo.GetByEmail(ctx, "admin@zzbuddy.local")
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		log.Fatal(err)
	}
	if existingAdmin != nil {
		log.Println("Account already exists. Password and role unchanged.")
		return
	}

	// Hash password
	adminPassword := os.Getenv("ADMIN_PASSWORD")
	if len(adminPassword) < 12 || len(adminPassword) > 72 {
		log.Fatal("Set ADMIN_PASSWORD to a private password of 12 to 72 bytes")
	}
	passwordHash, err := utils.HashPassword(adminPassword)
	if err != nil {
		log.Fatalf("Failed to hash password: %v", err)
	}

	// Create admin user
	admin := &model.User{
		ID:           uuid.New(),
		Username:     "admin",
		Email:        "admin@zzbuddy.local",
		PasswordHash: passwordHash,
		Role:         model.RoleAdmin,
		CreatedAt:    time.Now(),
		UpdatedAt:    time.Now(),
	}

	if err := userRepo.Create(ctx, admin); err != nil {
		log.Fatalf("Failed to create admin user: %v", err)
	}

	log.Println("Created admin@zzbuddy.local")
}

func getEnv(key, defaultValue string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return defaultValue
}
