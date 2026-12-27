package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestDatabasePasswordConfiguration(t *testing.T) {
	for _, tc := range []struct {
		name, field, env, want string
	}{
		{"external authentication", "${DB_PASSWORD}", "", ""},
		{"ignore legacy template default", "${DB_PASSWORD:fixture-default}", "", ""},
		{"explicit environment", "${DB_PASSWORD:fixture-default}", "fixture-env", "fixture-env"},
		{"explicit YAML", "fixture-config", "", "fixture-config"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			t.Setenv("DB_PASSWORD", tc.env)
			path := filepath.Join(t.TempDir(), "config.yaml")
			data := "database:\n  password: '" + tc.field + "'\njwt:\n  expire_time: 24\n"
			if err := os.WriteFile(path, []byte(data), 0600); err != nil {
				t.Fatal(err)
			}
			cfg, err := LoadConfig(path)
			if err != nil {
				t.Fatal(err)
			}
			if cfg.Database.Password != tc.want {
				t.Fatal("unexpected password resolution")
			}
		})
	}
}

func TestLoadConfig(t *testing.T) {
	t.Setenv("JWT_SECRET", "")
	t.Setenv("DB_PORT", "5555")
	t.Setenv("OPENAI_ENABLED", "true")
	t.Setenv("DB_PASSWORD", "a\"b\nc:# \\d")
	path := filepath.Join(t.TempDir(), "config.yaml")
	example, err := os.ReadFile("../../config/config.example.yaml")
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(filepath.Dir(path), "config.example.yaml"), example, 0600); err != nil {
		t.Fatal(err)
	}
	load := func() *Config {
		t.Helper()
		cfg, err := LoadConfig(path)
		if err != nil {
			t.Fatal(err)
		}
		return cfg
	}
	cfg := load()
	if cfg.Database.Password != os.Getenv("DB_PASSWORD") || cfg.Database.Port != 5555 || !cfg.LLM.Providers["openai"].Enabled {
		t.Fatal("configuration did not preserve scalar values")
	}
	if len(cfg.JWT.Secret) < 32 || cfg.JWT.Secret == load().JWT.Secret {
		t.Fatal("missing JWT_SECRET must generate a fresh signing key")
	}
	if err := os.WriteFile(path, []byte("jwt:\n  secret: '${JWT_SECRET:legacy-key}'\n  expire_time: 24\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if load().JWT.Secret == "legacy-key" {
		t.Fatal("using a shared fallback secret")
	}
	t.Setenv("JWT_SECRET", "test-secret-with-\n-and-\"-and-$")
	if load().JWT.Secret != os.Getenv("JWT_SECRET") {
		t.Fatal("configured secret was changed")
	}
}
