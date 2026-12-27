// Package testdb supplies isolated, opt-in PostgreSQL integration tests.
package testdb

import (
	"database/sql"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/google/uuid"
	"github.com/lib/pq"
)

// Open creates a disposable database. The supplied DSN is used only for
// creating and dropping that database, never for application migrations.
func Open(t *testing.T) *postgres.DB {
	t.Helper()
	dsn := os.Getenv("ZZBUDDY_TEST_DSN")
	if dsn == "" {
		t.Skip("set ZZBUDDY_TEST_DSN to a PostgreSQL URL with CREATEDB permission")
	}
	u, err := url.Parse(dsn)
	if err != nil || (u.Scheme != "postgres" && u.Scheme != "postgresql") || u.Query().Has("dbname") {
		t.Fatal("invalid PostgreSQL test URL")
	}
	admin, err := sql.Open("postgres", dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { admin.Close() })
	name := "zzbuddy_test_" + strings.ReplaceAll(uuid.NewString(), "-", "")
	if _, err := admin.Exec("CREATE DATABASE " + pq.QuoteIdentifier(name)); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		if _, err := admin.Exec("DROP DATABASE " + pq.QuoteIdentifier(name)); err != nil {
			t.Error(err)
		}
	})
	u.Path = "/" + name
	db, err := sql.Open("postgres", u.String())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	var current string
	if err := db.QueryRow("SELECT current_database()").Scan(&current); err != nil || current != name {
		t.Fatalf("cannot verify test database: %v", err)
	}
	_, file, _, _ := runtime.Caller(0)
	for _, migration := range []string{"001_init.up.sql", "003_add_role_column.sql", "004_add_pet_image.sql"} {
		script, err := os.ReadFile(filepath.Join(filepath.Dir(file), "../../migrations", migration))
		if err != nil {
			t.Fatal(err)
		}
		if _, err := db.Exec(string(script)); err != nil {
			t.Fatalf("%s: %v", migration, err)
		}
	}
	return &postgres.DB{DB: db}
}
