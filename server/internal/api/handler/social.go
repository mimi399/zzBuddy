package handler

import (
	"database/sql"
	"errors"

	"github.com/ccbuddy/server/internal/service"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

// SocialHandler handles social endpoints
type SocialHandler struct {
	friendService *service.FriendService
	plazaService  *service.PlazaService
}

// NewSocialHandler creates a new social handler
func NewSocialHandler(friendService *service.FriendService, plazaService *service.PlazaService) *SocialHandler {
	return &SocialHandler{
		friendService: friendService,
		plazaService:  plazaService,
	}
}

// GetFriends returns user's friend list
func (h *SocialHandler) GetFriends(c *gin.Context) {
	userID, _ := c.Get("user_id")
	uid, _ := uuid.Parse(userID.(string))

	friends, err := h.friendService.GetFriends(c.Request.Context(), uid)
	if err != nil {
		utils.InternalError(c, "Failed to get friends")
		return
	}

	utils.SuccessResponse(c, friends)
}

// SendFriendRequest sends a friend request
func (h *SocialHandler) SendFriendRequest(c *gin.Context) {
	userID, _ := c.Get("user_id")
	uid, _ := uuid.Parse(userID.(string))

	var req struct {
		TargetUsername string `json:"target_username" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		utils.BadRequest(c, err.Error())
		return
	}

	if err := h.friendService.SendRequest(c.Request.Context(), uid, req.TargetUsername); err != nil {
		switch {
		case errors.Is(err, service.ErrUserNotFound):
			utils.NotFound(c, "User not found")
		case errors.Is(err, service.ErrCannotAddSelf):
			utils.BadRequest(c, "Cannot add yourself as a friend")
		case errors.Is(err, service.ErrAlreadyFriends), errors.Is(err, service.ErrRequestPending):
			utils.ErrorResponse(c, 409, err.Error())
		default:
			utils.InternalError(c, "Failed to send friend request")
		}
		return
	}

	utils.SuccessResponse(c, gin.H{"message": "Friend request sent"})
}

// AcceptFriendRequest accepts a friend request
func (h *SocialHandler) AcceptFriendRequest(c *gin.Context) {
	userID, _ := c.Get("user_id")
	uid, _ := uuid.Parse(userID.(string))

	requestID := c.Param("id")
	reqID, err := uuid.Parse(requestID)
	if err != nil {
		utils.BadRequest(c, "Invalid request ID")
		return
	}

	if err := h.friendService.AcceptRequest(c.Request.Context(), uid, reqID); err != nil {
		switch {
		case errors.Is(err, service.ErrNotAllowed):
			utils.Forbidden(c, "Not your friend request")
		case errors.Is(err, sql.ErrNoRows):
			utils.NotFound(c, "Friend request not found")
		case errors.Is(err, service.ErrRequestClosed):
			utils.ErrorResponse(c, 409, err.Error())
		default:
			utils.InternalError(c, "Failed to accept friend request")
		}
		return
	}

	utils.SuccessResponse(c, gin.H{"message": "Friend request accepted"})
}

// DeleteFriend removes a friend
func (h *SocialHandler) DeleteFriend(c *gin.Context) {
	userID, _ := c.Get("user_id")
	uid, _ := uuid.Parse(userID.(string))

	friendID := c.Param("id")
	fid, err := uuid.Parse(friendID)
	if err != nil {
		utils.BadRequest(c, "Invalid friend ID")
		return
	}

	if err := h.friendService.RemoveFriend(c.Request.Context(), uid, fid); err != nil {
		utils.InternalError(c, "Failed to remove friend")
		return
	}

	utils.SuccessResponse(c, gin.H{"message": "Friend removed"})
}

// GetFriendRequests returns pending friend requests
func (h *SocialHandler) GetFriendRequests(c *gin.Context) {
	userID, _ := c.Get("user_id")
	uid, _ := uuid.Parse(userID.(string))

	requests, err := h.friendService.GetPendingRequests(c.Request.Context(), uid)
	if err != nil {
		utils.InternalError(c, "Failed to get friend requests")
		return
	}

	utils.SuccessResponse(c, requests)
}

// GetPlazaPets returns pets in the plaza
func (h *SocialHandler) GetPlazaPets(c *gin.Context) {
	pets, err := h.plazaService.GetOnlinePets(c.Request.Context())
	if err != nil {
		utils.InternalError(c, "Failed to get plaza pets")
		return
	}

	utils.SuccessResponse(c, pets)
}

// GetPlazaMessages returns plaza chat history
func (h *SocialHandler) GetPlazaMessages(c *gin.Context) {
	messages, err := h.plazaService.GetRecentMessages(c.Request.Context(), 50)
	if err != nil {
		utils.InternalError(c, "Failed to get plaza messages")
		return
	}

	utils.SuccessResponse(c, messages)
}
