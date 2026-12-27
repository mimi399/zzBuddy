# 单机 HTTPS 部署

本目录的 Compose 配置叠加在 `server/docker-compose.yaml` 上。Caddy 在公网监听 TCP 80 和 443，为指定域名签发 HTTPS 证书。Next.js、Go、PostgreSQL 和 Redis 使用容器网络通信。

## 准备 Linux 主机

将域名的 A 记录指向这台主机。如果设置了 AAAA 记录，IPv6 也需要到达同一主机。安装支持 `!reset` 的 Docker Compose（如 v2.24.4 以上），为 Caddy 开放 TCP 80、443，准备 OpenSSL。以下命令均在仓库的 `server/` 目录执行。

首次安装时运行以下命令，输入域名，例如 `buddy.example.org`。凭据只写到本机受限文件。已有数据库卷的升级，请在受限环境文件中配置数据库角色当前的密码与原 JWT 密钥。

```sh
umask 077
printf '部署域名（只输入主机名）> '
read -r domain
( set -eC
  db_password=$(openssl rand -hex 32)
  jwt_secret=$(openssl rand -hex 32)
  {
    printf 'PUBLIC_HOST=%s\n' "$domain"
    printf 'DB_PASSWORD=%s\n' "$db_password"
    printf 'JWT_SECRET=%s\n' "$jwt_secret"
  } > .env.production
)
```

```sh
docker compose --env-file .env.production -f docker-compose.yaml -f deploy/compose.production.yaml config --quiet
docker compose --env-file .env.production -f docker-compose.yaml -f deploy/compose.production.yaml up -d --build
```

## 验收

- 打开 HTTPS 站点，检查 `/health` 返回 200 和数据库正常状态。首次签发证书需等待 DNS 生效。
- 注册并登录，上传一张桌宠图片后刷新页面。浏览器应从同一域名的 `/uploads/` 读取图片。
- 打开广场并确认浏览器的安全 WebSocket 连接 `/ws` 完成升级。反向代理保留完整路径，向 Go 转发 WebSocket 和 API 请求。
- PostgreSQL、Redis、上传图片和证书使用命名卷。更新时沿用同一个 Compose 项目及环境文件。
- 聊天功能需在后台配置可用的模型供应商或可达的 Ollama 地址。

Go 的限流器默认以直连地址计数，反向代理部署时访客会共用代理地址的额度。要按访客 IP 限流，需要针对实际入口配置可信代理。
