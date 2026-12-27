package main

import (
	"context"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/ccbuddy/server/internal/api"
	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/ccbuddy/server/internal/ws"
	"github.com/ccbuddy/server/pkg/llm"
	"github.com/joho/godotenv"
)

func main() {
	// Load .env file if exists
	if err := godotenv.Load(); err != nil {
		log.Println("No .env file found, using environment variables")
	}

	// Load configuration
	config, err := LoadConfig("config/config.yaml")
	if err != nil {
		log.Fatalf("Failed to load config: %v", err)
	}

	// Initialize LLM gateway
	llmGateway := llm.NewGateway(config.LLM)
	log.Printf("LLM Gateway initialized with %d providers", len(config.LLM.Providers))

	// Initialize WebSocket Hub
	hub := ws.NewHub()

	// Connect to database
	db, err := postgres.NewDB(
		config.Database.Host,
		config.Database.Port,
		config.Database.User,
		config.Database.Password,
		config.Database.DBName,
		config.Database.SSLMode,
	)
	if err != nil {
		log.Printf("Warning: Failed to connect to database: %v", err)
		log.Println("Running in simplified mode without database")
		// Setup simplified router without database
		router := api.SetupRouter(config.JWT.Secret, config.JWT.ExpireTime, hub, llmGateway)
		startServer(router, config.Server)
		return
	}
	defer db.Close()
	log.Println("Database connected")

	// Setup router with database
	router := api.SetupRouterWithDB(
		config.JWT.Secret,
		config.JWT.ExpireTime,
		db,
		hub,
		llmGateway,
	)

	startServer(router, config.Server)
}

func startServer(handler http.Handler, config ServerConfig) {
	srv := &http.Server{
		Addr:              ":" + config.Port,
		Handler:           handler,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       time.Duration(config.ReadTimeout) * time.Second,
		WriteTimeout:      time.Duration(config.WriteTimeout) * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	// Start server in goroutine
	go func() {
		log.Printf("Server starting on port %s", config.Port)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("Failed to start server: %v", err)
		}
	}()

	// Graceful shutdown
	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit
	log.Println("Shutting down server...")

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if err := srv.Shutdown(ctx); err != nil {
		log.Fatalf("Server forced to shutdown: %v", err)
	}

	log.Println("Server exited")
}
