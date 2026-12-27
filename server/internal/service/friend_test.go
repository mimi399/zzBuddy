package service

import (
	"context"
	"errors"
	"testing"

	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/ccbuddy/server/internal/testdb"
	"github.com/google/uuid"
)

func TestConcurrentFriendRequests(t *testing.T) {
	db := testdb.Open(t)
	ctx := context.Background()
	a, b := uuid.New(), uuid.New()
	if _, err := db.Exec(`INSERT INTO users(id,username,email,password_hash) VALUES
        ($1,'alice','alice@example.org','unused'),($2,'bob','bob@example.org','unused')`, a, b); err != nil {
		t.Fatal(err)
	}
	s := NewFriendService(postgres.NewFriendRepository(db), postgres.NewUserRepository(db))
	results := make(chan error, 8)
	for i := 0; i < 4; i++ {
		go func() { results <- s.SendRequest(ctx, a, "bob") }()
		go func() { results <- s.SendRequest(ctx, b, "alice") }()
	}
	created := 0
	for i := 0; i < cap(results); i++ {
		if err := <-results; err == nil {
			created++
		} else if !errors.Is(err, ErrRequestPending) {
			t.Error(err)
		}
	}
	if created != 1 {
		t.Fatalf("expected exactly one friendship, got %d", created)
	}
	var id, from, to uuid.UUID
	if err := db.QueryRow("SELECT id,user_id,friend_id FROM friendships").Scan(&id, &from, &to); err != nil {
		t.Fatal(err)
	}
	if err := s.AcceptRequest(ctx, from, id); !errors.Is(err, ErrNotAllowed) {
		t.Fatalf("sender accepted own request: %v", err)
	}
	if err := s.AcceptRequest(ctx, to, id); err != nil {
		t.Fatal(err)
	}
	if err := s.AcceptRequest(ctx, to, id); !errors.Is(err, ErrRequestClosed) {
		t.Fatalf("repeat acceptance: %v", err)
	}
	if err := s.SendRequest(ctx, b, "alice"); !errors.Is(err, ErrAlreadyFriends) {
		t.Fatal(err)
	}
	if list, err := s.GetFriends(ctx, to); err != nil || len(list) != 1 || list[0].FriendID != from {
		t.Fatalf("incorrect friend list: %v", err)
	}
	if err := s.RemoveFriend(ctx, to, from); err != nil {
		t.Fatal(err)
	}
	if list, err := s.GetFriends(ctx, from); err != nil || len(list) != 0 {
		t.Fatalf("friend still present: %v", err)
	}
}
