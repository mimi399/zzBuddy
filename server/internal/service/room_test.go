package service

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/ccbuddy/server/internal/testdb"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/google/uuid"
)

func TestRoomAdmission(t *testing.T) {
	db := testdb.Open(t)
	rooms := postgres.NewRoomRepository(db)
	members := postgres.NewRoomMemberRepository(db)
	s := NewRoomService(rooms, members)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	var users [12]uuid.UUID
	for i := range users {
		users[i] = uuid.New()
		name := fmt.Sprintf("user%d", i)
		if _, err := db.ExecContext(ctx, `
			INSERT INTO users(id,username,email,password_hash) VALUES ($1,$2,$3,'unused')
		`, users[i], name, name+"@example.com"); err != nil {
			t.Fatal(err)
		}
	}
	owner, guest := users[0], users[1]
	room := &model.Room{ID: uuid.New(), OwnerID: owner, Name: "public", MaxMembers: 4, IsPublic: true, CreatedAt: time.Now()}
	if err := s.Create(ctx, room); err != nil {
		t.Fatal(err)
	}
	if room.MemberCount != 1 || room.HasPassword {
		t.Fatal("expected the owner as the first member")
	}
	// Concurrent retries by each user must not overfill the room or fail on
	// the unique key. Both attempts from an admitted user must succeed.
	start := make(chan struct{})
	results := make(chan error, 2*len(users))
	for _, uid := range users {
		for i := 0; i < 2; i++ {
			go func(uid uuid.UUID) {
				<-start
				results <- s.Join(ctx, uid, room.ID, "")
			}(uid)
		}
	}
	close(start)
	success := 0
	for i := 0; i < cap(results); i++ {
		err := <-results
		if err == nil {
			success++
		} else if !errors.Is(err, ErrRoomFull) {
			t.Errorf("unexpected join error: %v", err)
		}
	}
	list, err := s.GetPublicRooms(ctx)
	if err != nil || len(list) != 1 || list[0].MemberCount != room.MaxMembers || success != 2*room.MaxMembers {
		t.Fatalf("unexpected admissions: %d, rooms: %+v, err: %v", success, list, err)
	}
	if err := s.Delete(ctx, guest, room.ID); !errors.Is(err, ErrNotOwner) {
		t.Fatalf("non-owner deletion: %v", err)
	}

	hash, err := utils.HashPassword("private")
	if err != nil {
		t.Fatal(err)
	}
	private := &model.Room{ID: uuid.New(), OwnerID: owner, Name: "private", MaxMembers: 2, PasswordHash: hash, CreatedAt: time.Now()}
	if err := s.Create(ctx, private); err != nil {
		t.Fatal(err)
	}
	if _, err := s.GetByID(ctx, guest, private.ID); !errors.Is(err, sql.ErrNoRows) {
		t.Fatalf("non-member can read private room: %v", err)
	}
	if err := s.Join(ctx, guest, private.ID, "wrong"); !errors.Is(err, ErrInvalidPassword) {
		t.Fatalf("wrong password: %v", err)
	}
	if err := s.Join(ctx, guest, private.ID, "private"); err != nil {
		t.Fatal(err)
	}
	if err := s.Join(ctx, guest, private.ID, ""); err != nil {
		t.Fatalf("repeat join must succeed: %v", err)
	}
	details, err := s.GetByID(ctx, guest, private.ID)
	if err != nil || !details.HasPassword || details.MemberCount != 2 || details.PasswordHash != "" {
		t.Fatalf("wrong private room details: %v", err)
	}
	if err := s.Leave(ctx, guest, private.ID); err != nil {
		t.Fatal(err)
	}
	ids, err := members.MemberIDs(ctx, private.ID)
	if _, ok := ids[owner.String()]; err != nil || !ok || len(ids) != 1 {
		t.Fatalf("unexpected members after leave: %v, %v", ids, err)
	}
	if err := s.Delete(ctx, owner, private.ID); err != nil {
		t.Fatal(err)
	}
	if ids, err := members.MemberIDs(ctx, private.ID); err != nil || len(ids) != 0 {
		t.Fatalf("room deletion left subscriptions: %v, %v", ids, err)
	}
}
