.PHONY: build run test clean docker-up docker-down migrate

# Build the server
build:
	go build -o bin/server ./cmd/server

# Run the server
run:
	go run ./cmd/server

# Run tests
test:
	go test -v ./...

# Clean build artifacts
clean:
	rm -rf bin/

# Start Docker services
docker-up:
	docker-compose up -d

# Stop Docker services
docker-down:
	docker-compose down

# View Docker logs
docker-logs:
	docker-compose logs -f server

# Run database migrations
migrate:
	@echo "Run migrations manually or use a migration tool like golang-migrate"

# Generate go.sum
deps:
	go mod tidy
	go mod download

# Format code
fmt:
	go fmt ./...

# Lint code
lint:
	go vet ./...

# Development mode with hot reload (requires air)
dev:
	air

# Build for production
build-prod:
	CGO_ENABLED=0 GOOS=linux go build -a -installsuffix cgo -o bin/server ./cmd/server

# Build for Windows
build-win:
	GOOS=windows GOARCH=amd64 go build -o bin/server.exe ./cmd/server

# Build for macOS
build-mac:
	GOOS=darwin GOARCH=amd64 go build -o bin/server-mac ./cmd/server
