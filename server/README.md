# zzBuddy Server

Go 后端服务，提供 REST API 和 WebSocket 支持。

## 开发环境

### 前置要求

- Go 1.22+
- Docker & Docker Compose (用于 PostgreSQL 和 Redis)
- Air (可选，用于热重载)

### 安装 Air (热重载工具)

```bash
go install github.com/air-verse/air@latest
```

## 快速开始

在 `server/` 下执行。使用本机 Go 时，只启动数据库和缓存，避免重复占用 3001 端口。

首次运行 Compose 前，将 `.env.example` 复制为 `.env`，在其中将 `DB_PASSWORD` 设为本环境专用的随机口令。Compose 和本机 Go 服务都会读取该文件。

```sh
docker compose up -d postgres redis
go run ./cmd/server
```

需要热重载时可用 `air` 启动 Go 服务。要让 Compose 同时运行后端，使用 `docker compose up -d --build`，Web 仍单独启动。API 默认地址为 `http://localhost:3001/api`。

- 本机优先读取 `config/config.yaml`，文件不存在时读取 `config/config.example.yaml`。Docker 镜像只包含示例配置，通过 Compose 环境变量配置服务。
- 使用已有数据库卷时，`DB_PASSWORD` 需匹配数据库角色当前的密码。曾用旧版默认口令的部署应先在 PostgreSQL 中更换角色密码，再同步更新服务配置。直接连接已配置其他认证方式的外部 PostgreSQL 时，可以留空密码。
- 正式部署请配置独立的随机 `JWT_SECRET`。
- 使用示例配置且未设置 `JWT_SECRET` 时，服务每次启动生成临时密钥。重启后需要重新登录。浏览器来源可通过逗号分隔的 `CORS_ALLOWED_ORIGINS` 配置，HTTP 和 WebSocket 共用。
- `GET /health` 在数据库未就绪时返回 503。如果服务在启动时无法连接数据库，请在数据库恢复后重启后端。
- 需要管理员时设置 `ADMIN_PASSWORD`（12～72 字节），执行 `go run ./cmd/seed`。它只新建 `admin@zzbuddy.local`，已有账号的角色和密码保持原样。普通用户通过前端或 API 注册。
- 新数据库卷自动执行 001、003 和 004。升级已有数据库时按需手动应用缺失迁移。旧环境中使用过默认密码的管理员需另行修改密码。

## 验证

```sh
go build ./...
go vet ./...
go test ./...
go test -race ./internal/... ./pkg/... ./cmd/...
```

数据库集成测试默认跳过。将 `ZZBUDDY_TEST_DSN` 设为隔离 PostgreSQL 测试实例的连接 URL 后重新运行。测试连接需要建库权限。每个用例创建、迁移并在结束时删除独立的临时数据库。

## 常用接口

| 端点 | 行为 |
|------|------|
| `POST /api/auth/register` 和 `POST /api/auth/login` | 注册、登录。登录使用邮箱和密码 |
| `GET /api/auth/me` 和 `POST /api/auth/refresh` | 获取资料、刷新有效令牌 |
| `GET /api/pet` | 查询当前用户的宠物，未领养时返回 404 |
| `POST /api/pet` | 提交 `{"name":"小布","species":"fox"}`，重复领养返回 409 |
| `PUT /api/pet` 和 `POST /api/pet/sync` | 编辑资料、同步宠物状态 |
| `POST /api/pet/image` | 提交 multipart 的 `image` 字段，文件上限 5 MiB |
| `POST /api/rooms/:id/join` | 加入房间，私有房间需要密码 |
| `POST /api/llm/chat` | LLM 对话 |
| `GET /ws` | 原生客户端使用 Bearer 请求头，浏览器使用 `token` 查询参数。订阅房间前须先通过 REST 加入 |

受保护的 HTTP 接口使用 `Authorization: Bearer <token>`。浏览器使用查询参数握手时，请同时检查反向代理的访问日志脱敏配置。

## 项目结构

```
server/
├── cmd/
│   └── server/        # 入口点
├── internal/
│   ├── api/           # HTTP 路由和处理
│   ├── model/         # 数据模型
│   ├── repository/    # 数据访问层
│   ├── service/       # 业务逻辑
│   └── ws/            # WebSocket
├── pkg/
│   └── llm/           # LLM 集成
├── config/            # 配置文件
├── migrations/        # 数据库迁移
└── docker-compose.yaml
```

## LLM 支持

支持以下 LLM 提供商:
- Ollama (本地)
- OpenAI
- Anthropic Claude
- DeepSeek
