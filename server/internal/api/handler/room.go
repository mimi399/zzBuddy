package handler

import (
	"database/sql"
	"errors"
	"io"
	"strings"
	"time"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/service"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

// RoomHandler handles room endpoints
type RoomHandler struct {
	roomService *service.RoomService
}

// NewRoomHandler creates a new room handler
func NewRoomHandler(roomService *service.RoomService) *RoomHandler {
	return &RoomHandler{roomService: roomService}
}

func roomRequestIDs(c *gin.Context) (uuid.UUID, uuid.UUID, bool) {
	uid, ok := currentUserID(c)
	if !ok {
		return uuid.Nil, uuid.Nil, false
	}
	rid, err := uuid.Parse(c.Param("id"))
	if err != nil || rid == uuid.Nil {
		utils.BadRequest(c, "Invalid room ID")
		return uuid.Nil, uuid.Nil, false
	}
	return uid, rid, true
}

// GetRooms returns list of available rooms
func (h *RoomHandler) GetRooms(c *gin.Context) {
	rooms, err := h.roomService.GetPublicRooms(c.Request.Context())
	if err != nil {
		utils.InternalError(c, "Failed to get rooms")
		return
	}

	utils.SuccessResponse(c, rooms)
}

// CreateRoom creates a new room
func (h *RoomHandler) CreateRoom(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}

	var req model.CreateRoomRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		utils.BadRequest(c, err.Error())
		return
	}
	req.Name = strings.TrimSpace(req.Name)
	if req.Name == "" {
		utils.BadRequest(c, "Room name required")
		return
	}
	if req.MaxMembers < 0 || req.MaxMembers > 500 {
		utils.BadRequest(c, "max_members must be between 1 and 500, or 0 for the default")
		return
	}
	if req.MaxMembers == 0 {
		req.MaxMembers = 20
	}
	if !req.IsPublic && strings.TrimSpace(req.Password) == "" {
		utils.BadRequest(c, "Private rooms require a password")
		return
	}
	if len(req.Password) > 72 {
		utils.BadRequest(c, "Room password must be at most 72 bytes")
		return
	}

	room := &model.Room{
		ID:          uuid.New(),
		OwnerID:     uid,
		Name:        req.Name,
		Description: req.Description,
		MaxMembers:  req.MaxMembers,
		IsPublic:    req.IsPublic,
		CreatedAt:   time.Now(),
	}

	if req.Password != "" {
		hash, err := utils.HashPassword(req.Password)
		if err != nil {
			utils.InternalError(c, "Failed to create room")
			return
		}
		room.PasswordHash = hash
	}

	if err := h.roomService.Create(c.Request.Context(), room); err != nil {
		utils.InternalError(c, "Failed to create room")
		return
	}

	utils.SuccessResponse(c, room)
}

// GetRoom returns room info
func (h *RoomHandler) GetRoom(c *gin.Context) {
	uid, rid, ok := roomRequestIDs(c)
	if !ok {
		return
	}
	room, err := h.roomService.GetByID(c.Request.Context(), uid, rid)
	if errors.Is(err, sql.ErrNoRows) {
		utils.NotFound(c, "Room not found")
		return
	}
	if err != nil {
		utils.InternalError(c, "Failed to get room")
		return
	}

	utils.SuccessResponse(c, room)
}

// JoinRoom joins a room
func (h *RoomHandler) JoinRoom(c *gin.Context) {
	uid, rid, ok := roomRequestIDs(c)
	if !ok {
		return
	}

	var req struct {
		Password string `json:"password"`
	}
	if err := c.ShouldBindJSON(&req); err != nil && !errors.Is(err, io.EOF) {
		utils.BadRequest(c, "Invalid join request")
		return
	}
	if len(req.Password) > 72 {
		utils.BadRequest(c, "Room password must be at most 72 bytes")
		return
	}

	if err := h.roomService.Join(c.Request.Context(), uid, rid, req.Password); err != nil {
		if errors.Is(err, sql.ErrNoRows) || errors.Is(err, service.ErrNotAllowed) {
			utils.NotFound(c, "Room not found")
			return
		}
		if err == service.ErrRoomFull {
			utils.ErrorResponse(c, 403, "Room is full")
			return
		}
		if err == service.ErrInvalidPassword {
			utils.ErrorResponse(c, 403, "Invalid password")
			return
		}
		utils.InternalError(c, "Failed to join room")
		return
	}

	utils.SuccessResponse(c, gin.H{
		"message": "Joined room successfully",
	})
}

// LeaveRoom leaves a room
func (h *RoomHandler) LeaveRoom(c *gin.Context) {
	uid, rid, ok := roomRequestIDs(c)
	if !ok {
		return
	}

	if err := h.roomService.Leave(c.Request.Context(), uid, rid); err != nil {
		utils.InternalError(c, "Failed to leave room")
		return
	}

	utils.SuccessResponse(c, gin.H{
		"message": "Left room successfully",
	})
}

// DeleteRoom deletes a room (owner only)
func (h *RoomHandler) DeleteRoom(c *gin.Context) {
	uid, rid, ok := roomRequestIDs(c)
	if !ok {
		return
	}

	if err := h.roomService.Delete(c.Request.Context(), uid, rid); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			utils.NotFound(c, "Room not found")
			return
		}
		if err == service.ErrNotOwner {
			utils.Forbidden(c, "Only room owner can delete room")
			return
		}
		utils.InternalError(c, "Failed to delete room")
		return
	}

	utils.SuccessResponse(c, gin.H{
		"message": "Room deleted successfully",
	})
}
