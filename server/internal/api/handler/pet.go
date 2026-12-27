package handler

import (
	"database/sql"
	"errors"
	"fmt"
	"image"
	_ "image/gif"
	_ "image/jpeg"
	_ "image/png"
	"io"
	"mime/multipart"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/ccbuddy/server/internal/model"
	"github.com/ccbuddy/server/internal/service"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	_ "golang.org/x/image/webp"
)

const (
	maxUploadSize = 5 * 1024 * 1024 // 5MB
	uploadDir     = "uploads/pets"
)

// PetHandler handles pet endpoints
type PetHandler struct {
	petService *service.PetService
}

// NewPetHandler creates a new pet handler
func NewPetHandler(petService *service.PetService) *PetHandler {
	return &PetHandler{petService: petService}
}

func currentUserID(c *gin.Context) (uuid.UUID, bool) {
	raw, exists := c.Get("user_id")
	if !exists {
		utils.Unauthorized(c, "Not authenticated")
		return uuid.Nil, false
	}
	idStr, ok := raw.(string)
	if !ok {
		utils.Unauthorized(c, "Invalid user identity")
		return uuid.Nil, false
	}
	uid, err := uuid.Parse(idStr)
	if err != nil {
		utils.Unauthorized(c, "Invalid user identity")
		return uuid.Nil, false
	}
	return uid, true
}

func petError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, sql.ErrNoRows):
		utils.NotFound(c, "Pet not found")
	case errors.Is(err, service.ErrPetAlreadyExists):
		utils.ErrorResponse(c, http.StatusConflict, "You already have a pet")
	case errors.Is(err, service.ErrInvalidInput):
		utils.BadRequest(c, "Invalid pet data")
	default:
		utils.InternalError(c, "Failed to access pet")
	}
}

func (h *PetHandler) CreatePet(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req struct {
		Name    string `json:"name"`
		Species string `json:"species"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		utils.BadRequest(c, "Invalid pet data")
		return
	}
	pet, err := h.petService.Create(c.Request.Context(), uid, req.Name, req.Species)
	if err != nil {
		petError(c, err)
		return
	}
	utils.SuccessResponse(c, pet)
}

func (h *PetHandler) GetPet(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	pet, err := h.petService.GetByUserID(c.Request.Context(), uid)
	if err != nil {
		petError(c, err)
		return
	}
	utils.SuccessResponse(c, pet)
}

func (h *PetHandler) UpdatePet(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req model.PetUpdate
	if err := c.ShouldBindJSON(&req); err != nil {
		utils.BadRequest(c, "Invalid pet data")
		return
	}
	pet, err := h.petService.Update(c.Request.Context(), uid, model.PetSync{PetUpdate: req})
	if err != nil {
		petError(c, err)
		return
	}
	utils.SuccessResponse(c, pet)
}

func (h *PetHandler) SyncPet(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req model.PetSyncRequest
	if err := c.ShouldBindJSON(&req); err != nil || req.Pet == nil {
		utils.BadRequest(c, "Invalid pet payload")
		return
	}
	pet, err := h.petService.Update(c.Request.Context(), uid, *req.Pet)
	if err != nil {
		petError(c, err)
		return
	}
	utils.SuccessResponse(c, gin.H{"message": "Pet synced successfully", "pet": pet})
}

// UploadPetImage handles pet image upload
func (h *PetHandler) UploadPetImage(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}

	// Limit total multipart body size to avoid memory/disk abuse.
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxUploadSize+1<<20)

	// Parse multipart form
	file, header, err := c.Request.FormFile("image")
	if err != nil {
		utils.BadRequest(c, "No image file provided or file too large")
		return
	}
	defer file.Close()

	if header.Size <= 0 || header.Size > maxUploadSize {
		utils.BadRequest(c, "File too large (max 5MB)")
		return
	}

	// Validate file extension and actual content type (magic bytes)
	ext := strings.ToLower(filepath.Ext(header.Filename))
	if !validateFileType(file, ext) {
		utils.BadRequest(c, "File content is not a supported image")
		return
	}

	// Create upload directory
	if err := os.MkdirAll(uploadDir, 0755); err != nil {
		utils.InternalError(c, "Failed to create upload directory")
		return
	}

	// Generate unique filename
	filename := fmt.Sprintf("%s%s", uuid.New().String(), ext)
	filePath := filepath.Join(uploadDir, filename)

	// Save file with a hard size limit (header.Size can be forged)
	dst, err := os.OpenFile(filePath, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0644)
	if err != nil {
		utils.InternalError(c, "Failed to save file")
		return
	}

	written, copyErr := io.Copy(dst, io.LimitReader(file, maxUploadSize+1))
	closeErr := dst.Close()
	if copyErr != nil || closeErr != nil || written > maxUploadSize {
		_ = os.Remove(filePath)
		utils.BadRequest(c, "File too large (max 5MB)")
		return
	}

	// Update pet image URL
	imageURL := fmt.Sprintf("/uploads/pets/%s", filename)
	pet, err := h.petService.SetImage(c.Request.Context(), uid, imageURL)
	if err != nil {
		_ = os.Remove(filePath)
		petError(c, err)
		return
	}

	utils.SuccessResponse(c, gin.H{
		"message":   "Image uploaded successfully",
		"image_url": imageURL,
		"pet":       pet,
	})
}

// Decode just the image header. Reject mismatched extensions and oversized
// dimensions before saving data that would be expensive to display.
func validateFileType(file multipart.File, ext string) bool {
	cfg, format, err := image.DecodeConfig(file)
	if _, seekErr := file.Seek(0, io.SeekStart); err != nil || seekErr != nil {
		return false
	}
	if cfg.Width < 1 || cfg.Height < 1 || cfg.Width > 8192 || cfg.Height > 8192 || cfg.Width*cfg.Height > 16<<20 {
		return false
	}
	switch format {
	case "jpeg":
		return ext == ".jpg" || ext == ".jpeg"
	case "png", "gif", "webp":
		return ext == "."+format
	}
	return false
}
