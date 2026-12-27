package main

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"log"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/ccbuddy/server/pkg/llm"
	"gopkg.in/yaml.v3"
)

// Config represents the application configuration
type Config struct {
	Server   ServerConfig   `yaml:"server"`
	Database DatabaseConfig `yaml:"database"`
	Redis    RedisConfig    `yaml:"redis"`
	JWT      JWTConfig      `yaml:"jwt"`
	LLM      llm.LLMConfig  `yaml:"llm"`
}

// ServerConfig holds HTTP server settings
type ServerConfig struct {
	Port         string `yaml:"port"`
	ReadTimeout  int    `yaml:"read_timeout"`
	WriteTimeout int    `yaml:"write_timeout"`
}

// DatabaseConfig holds PostgreSQL connection settings
type DatabaseConfig struct {
	Host     string `yaml:"host"`
	Port     int    `yaml:"port"`
	User     string `yaml:"user"`
	Password string `yaml:"password"`
	DBName   string `yaml:"dbname"`
	SSLMode  string `yaml:"sslmode"`
}

// RedisConfig holds Redis connection settings
type RedisConfig struct {
	Host     string `yaml:"host"`
	Port     int    `yaml:"port"`
	Password string `yaml:"password"`
	DB       int    `yaml:"db"`
}

// JWTConfig holds JWT token settings
type JWTConfig struct {
	Secret     string `yaml:"secret"`
	ExpireTime int    `yaml:"expire_time"` // hours
}

// LoadConfig loads configuration from YAML file
func LoadConfig(path string) (*Config, error) {
	data, err := os.ReadFile(path)
	if os.IsNotExist(err) && filepath.Base(path) == "config.yaml" {
		data, err = os.ReadFile(filepath.Join(filepath.Dir(path), "config.example.yaml"))
	}
	if err != nil {
		return nil, err
	}

	// Expand scalar values after parsing. Quotes and newlines in credentials
	// must remain literal instead of modifying the YAML structure.
	var doc yaml.Node
	if err := yaml.Unmarshal(data, &doc); err != nil {
		return nil, err
	}
	expandValues(&doc)
	var config Config
	if err := doc.Decode(&config); err != nil {
		return nil, err
	}

	// Set defaults
	if config.Server.Port == "" {
		config.Server.Port = "3001"
	}
	if config.Server.ReadTimeout <= 0 {
		config.Server.ReadTimeout = 15
	}
	if config.Server.WriteTimeout <= 0 {
		config.Server.WriteTimeout = 75
	}
	if config.JWT.ExpireTime <= 0 {
		return nil, fmt.Errorf("jwt.expire_time must be positive")
	}
	if secret := os.Getenv("JWT_SECRET"); secret != "" {
		config.JWT.Secret = secret
	}
	if needsEphemeralJWTSecret(config.JWT.Secret) {
		var key [32]byte
		if _, err := rand.Read(key[:]); err != nil {
			return nil, err
		}
		config.JWT.Secret = hex.EncodeToString(key[:])
		log.Print("Using a temporary JWT key. Set JWT_SECRET to keep sessions across restarts.")
	}

	return &config, nil
}

// Known signing values from older configuration templates and the demo router
// must never be accepted as an installation-specific secret.
func needsEphemeralJWTSecret(secret string) bool {
	value := strings.TrimSpace(secret)
	if value == "" {
		return true
	}
	digest := sha256.Sum256([]byte(value))
	switch hex.EncodeToString(digest[:]) {
	case "ac5076ab0c6ae4bd2bb5808e2ade33f4c8c90b52db9f84c01a928d9bb5418196",
		"0d356ede0ba49981912e357d2b5ef4a870a721fd186a5b0881e7425f08b68e13",
		"048af2438891a89a3536ac09cc96ccbd34a1714e88cf8fdb63e6186dcc3ff89d",
		"2bb80d537b1da3e38bd30361aa855686bde0eacd7162fef6a25fe97bf527a25b":
		return true
	default:
		return false
	}
}

func expandValues(n *yaml.Node) {
	if n.Kind == yaml.ScalarNode && strings.Contains(n.Value, "$") {
		// Do not use a shared signing key from legacy sample defaults.
		if strings.HasPrefix(n.Value, "${JWT_SECRET:") {
			n.Value = os.Getenv("JWT_SECRET")
		} else {
			n.Value = expandEnvVars(n.Value)
		}
		if n.Style == 0 {
			n.Tag = "" // let YAML infer numeric values such as DB_PORT
		}
	}
	for _, child := range n.Content {
		expandValues(child)
	}
}

// expandEnvVars replaces ${VAR} or ${VAR:default} or $VAR with environment variable values
func expandEnvVars(s string) string {
	// Match ${VAR:default} or ${VAR} or $VAR
	re := regexp.MustCompile(`\$\{([^}:]+)(?::([^}]*))?\}|\$([A-Za-z_][A-Za-z0-9_]*)`)

	return re.ReplaceAllStringFunc(s, func(match string) string {
		// Handle ${VAR:default} or ${VAR}
		if strings.HasPrefix(match, "${") {
			// Extract content between ${ and }
			content := match[2 : len(match)-1]

			// Check for default value
			if colonIdx := strings.Index(content, ":"); colonIdx != -1 {
				name := content[:colonIdx]
				// Older database templates contain a shared password after the colon.
				if name == "DB_PASSWORD" {
					return os.Getenv(name)
				}
				defaultVal := content[colonIdx+1:]
				if val := os.Getenv(name); val != "" {
					return val
				}
				return defaultVal
			}
			return os.Getenv(content)
		}
		// Handle $VAR
		return os.Getenv(match[1:])
	})
}
