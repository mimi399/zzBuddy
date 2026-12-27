package handler

import (
	"database/sql"
	"errors"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/service"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/gin-gonic/gin"
)

// AuthHandler handles authentication endpoints
type AuthHandler struct {
	authService *service.AuthService
}

// NewAuthHandler creates a new auth handler
func NewAuthHandler(authService *service.AuthService) *AuthHandler {
	return &AuthHandler{authService: authService}
}

// Register handles user registration
func (h *AuthHandler) Register(c *gin.Context) {
	var req model.RegisterRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		utils.BadRequest(c, err.Error())
		return
	}

	user, err := h.authService.Register(c.Request.Context(), &req)
	if err != nil {
		if errors.Is(err, service.ErrUserAlreadyExists) {
			utils.ErrorResponse(c, 409, err.Error())
			return
		}
		if errors.Is(err, service.ErrInvalidInput) {
			utils.BadRequest(c, err.Error())
			return
		}
		utils.InternalError(c, "Failed to register user")
		return
	}

	utils.SuccessResponse(c, gin.H{
		"id":       user.ID,
		"username": user.Username,
		"email":    user.Email,
	})
}

// Login handles user login
func (h *AuthHandler) Login(c *gin.Context) {
	var req model.LoginRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		utils.BadRequest(c, err.Error())
		return
	}

	resp, err := h.authService.Login(c.Request.Context(), &req)
	if err != nil {
		if errors.Is(err, service.ErrInvalidCredentials) {
			utils.Unauthorized(c, "Invalid email or password")
			return
		}
		utils.InternalError(c, "Failed to login")
		return
	}

	utils.SuccessResponse(c, resp)
}

// RefreshToken refreshes a JWT token
func (h *AuthHandler) RefreshToken(c *gin.Context) {
	userID, exists := c.Get("user_id")
	if !exists {
		utils.Unauthorized(c, "Not authenticated")
		return
	}

	user, err := h.authService.GetUserByID(c.Request.Context(), userID.(string))
	if errors.Is(err, sql.ErrNoRows) {
		utils.Unauthorized(c, "User not found")
		return
	}
	if err != nil {
		utils.InternalError(c, "Failed to load user")
		return
	}

	token, expiresAt, err := h.authService.GenerateToken(
		user.ID.String(),
		user.Username,
		user.Email,
	)
	if err != nil {
		utils.InternalError(c, "Failed to generate token")
		return
	}

	utils.SuccessResponse(c, gin.H{
		"token":      token,
		"expires_at": expiresAt,
	})
}

// Logout handles user logout
func (h *AuthHandler) Logout(c *gin.Context) {
	utils.SuccessResponse(c, gin.H{"message": "Logged out successfully"})
}

// GetMe returns current user info
func (h *AuthHandler) GetMe(c *gin.Context) {
	userID, _ := c.Get("user_id")

	user, err := h.authService.GetUserByID(c.Request.Context(), userID.(string))
	if errors.Is(err, sql.ErrNoRows) {
		utils.Unauthorized(c, "User not found")
		return
	}
	if err != nil {
		utils.InternalError(c, "Failed to load user")
		return
	}

	utils.SuccessResponse(c, user)
}
