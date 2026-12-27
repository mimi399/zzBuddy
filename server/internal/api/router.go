package api

import (
	"context"
	"net/http"
	"strings"
	"time"

	"github.com/ccbuddy/server/internal/api/handler"
	"github.com/ccbuddy/server/internal/api/middleware"
	"github.com/ccbuddy/server/internal/repository/postgres"
	"github.com/ccbuddy/server/internal/service"
	"github.com/ccbuddy/server/internal/ws"
	"github.com/ccbuddy/server/pkg/llm"
	"github.com/ccbuddy/server/pkg/utils"
	"github.com/gin-gonic/gin"
	"github.com/gorilla/websocket"
)

// SetupRouter keeps authenticated, database-independent features available
// during a database outage. Never acknowledge a write we cannot persist.
func SetupRouter(jwtSecret string, jwtExpire int, hub *ws.Hub, gateway *llm.Gateway) *gin.Engine {
	return SetupRouterWithDB(jwtSecret, jwtExpire, nil, hub, gateway)
}

func SetupRouterWithDB(jwtSecret string, jwtExpire int, db *postgres.DB, hub *ws.Hub, gateway *llm.Gateway) *gin.Engine {
	router := gin.New()
	// Only direct peers are trusted for IP-based throttling.
	_ = router.SetTrustedProxies(nil)
	origins := middleware.AllowedOrigins()
	router.Use(wsCredentials, gin.Logger(), gin.Recovery(), origins.CORS())

	jwtManager := utils.NewJWTManager(jwtSecret, jwtExpire)
	auth := middleware.AuthMiddleware(jwtManager)
	upgrader := websocket.Upgrader{
		ReadBufferSize: 1024, WriteBufferSize: 1024,
		CheckOrigin: func(r *http.Request) bool {
			origin := r.Header.Get("Origin")
			return origin == "" || origins.Allows(origin)
		},
	}
	router.GET("/ws", auth, func(c *gin.Context) {
		conn, err := upgrader.Upgrade(c.Writer, c.Request, nil)
		if err != nil {
			return
		}
		client := &ws.Client{
			Hub: hub, Conn: conn, Send: make(chan []byte, 256),
			UserID: c.GetString("user_id"), ExpiresAt: c.GetTime("expires_at"),
		}
		hub.RegisterClient(client)
		go client.WritePump()
		go client.ReadPump()
	})
	router.GET("/health", func(c *gin.Context) {
		ctx, cancel := context.WithTimeout(c.Request.Context(), 2*time.Second)
		defer cancel()
		if db == nil || db.PingContext(ctx) != nil {
			c.JSON(http.StatusServiceUnavailable, gin.H{"status": "degraded", "database": "unavailable"})
			return
		}
		c.JSON(http.StatusOK, gin.H{"status": "ok"})
	})

	api := router.Group("/api", limitRequestBody)
	llmHandler := handler.NewLLMHandler(gateway)
	api.POST("/llm/chat", auth, llmHandler.Chat)
	api.GET("/llm/providers", auth, llmHandler.GetProviders)

	if db == nil {
		router.NoRoute(func(c *gin.Context) {
			if strings.HasPrefix(c.Request.URL.Path, "/api/") {
				utils.ErrorResponse(c, http.StatusServiceUnavailable, "Database unavailable")
				return
			}
			utils.NotFound(c, "Not found")
		})
		return router
	}

	userRepo := postgres.NewUserRepository(db)
	petRepo := postgres.NewPetRepository(db)
	roomMembers := postgres.NewRoomMemberRepository(db)
	hub.SetRoomMembership(roomMembers)

	authHandler := handler.NewAuthHandler(service.NewAuthService(userRepo, jwtManager))
	petHandler := handler.NewPetHandler(service.NewPetService(petRepo))
	roomHandler := handler.NewRoomHandler(service.NewRoomService(postgres.NewRoomRepository(db), roomMembers))
	socialHandler := handler.NewSocialHandler(
		service.NewFriendService(postgres.NewFriendRepository(db), userRepo),
		service.NewPlazaService(postgres.NewMessageRepository(db), petRepo, hub),
	)

	router.Static("/uploads", "./uploads")
	limiter := middleware.NewRateLimiter(20, 60)
	account := api.Group("/auth")
	account.POST("/register", limiter.Middleware(), authHandler.Register)
	account.POST("/login", limiter.Middleware(), authHandler.Login)
	account.POST("/refresh", auth, authHandler.RefreshToken)
	account.POST("/logout", authHandler.Logout)
	account.GET("/me", auth, authHandler.GetMe)

	pets := api.Group("/pet", auth)
	pets.GET("", petHandler.GetPet)
	pets.POST("", petHandler.CreatePet)
	pets.PUT("", petHandler.UpdatePet)
	pets.POST("/sync", petHandler.SyncPet)
	pets.POST("/image", petHandler.UploadPetImage)

	plaza := api.Group("/plaza", auth)
	plaza.GET("/pets", socialHandler.GetPlazaPets)
	plaza.GET("/messages", socialHandler.GetPlazaMessages)

	rooms := api.Group("/rooms", auth)
	rooms.GET("", roomHandler.GetRooms)
	rooms.POST("", roomHandler.CreateRoom)
	rooms.GET("/:id", roomHandler.GetRoom)
	rooms.POST("/:id/join", roomHandler.JoinRoom)
	rooms.POST("/:id/leave", roomHandler.LeaveRoom)
	rooms.DELETE("/:id", roomHandler.DeleteRoom)

	friends := api.Group("/friends", auth)
	friends.GET("", socialHandler.GetFriends)
	friends.POST("/request", socialHandler.SendFriendRequest)
	friends.POST("/accept/:id", socialHandler.AcceptFriendRequest)
	friends.DELETE("/:id", socialHandler.DeleteFriend)
	friends.GET("/requests", socialHandler.GetFriendRequests)
	return router
}

// Browsers cannot set WebSocket headers. Move the credential before Gin
// captures the URL for access logs and panic reports.
func wsCredentials(c *gin.Context) {
	if c.Request.URL.Path == "/ws" && c.Request.URL.RawQuery != "" {
		if token := strings.TrimSpace(c.Query("token")); token != "" && c.GetHeader("Authorization") == "" {
			c.Request.Header.Set("Authorization", "Bearer "+token)
		}
		c.Request.URL.RawQuery = ""
		c.Request.RequestURI = c.Request.URL.RequestURI()
	}
}

func limitRequestBody(c *gin.Context) {
	// Multipart uploads have a separate file and request limit.
	if c.FullPath() == "/api/pet/image" {
		return
	}
	const maxJSON = 2 << 20
	if c.Request.ContentLength > maxJSON {
		utils.ErrorResponse(c, http.StatusRequestEntityTooLarge, "Request body too large")
		c.Abort()
		return
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxJSON)
}
