# zzBuddy 开发指南

## 1. 第一次运行桌宠

改动画、皮肤或工作时钟时，只需运行 Godot。先用本地场景验证交互，再按功能接入模型、数据库或 Web。下文命令使用 **Windows PowerShell**，每个代码块默认从仓库根目录执行。后续章节沿用本节的 `$godot` 变量。

| 目标 | 需要启动的组件 | 章节 |
| --- | --- | --- |
| 修改界面、装扮或桌宠动作 | Godot 4.6.1 | 第 2 节 |
| 调整耕地、计薪、任务栏或托盘 | Godot，窗口测试需要 Windows 图形桌面 | 第 3、4 节 |
| 调试小布的聊天回复 | Godot 和 Ollama 或 cc-omlx | 第 5 节 |
| 联调账号、广场和房间 | Go、PostgreSQL，加上桌宠或 Web 客户端 | 第 6、7 节 |
| 运行回归测试、导出发布包 | 按改动范围准备工具和导出模板 | 第 8、9 节 |

### 启动与首次导入

将 Godot 4.6.1 的控制台程序加入 PATH，或把第一行改成本机可执行文件的完整路径。新检出的项目先导入 SVG 等资源。已有导入缓存时可直接运行最后一行。

```powershell
$godot = 'Godot_v4.6.1-stable_win64_console.exe'
& $godot --version
& $godot --headless --path desktop --import
& $godot --path desktop
```

需要在编辑器中调整场景时，运行 `& $godot --editor --path desktop`。项目入口是 [desktop/project.godot](desktop/project.godot)，主场景是 [desktop_pet.tscn](desktop/scenes/desktop_pet.tscn)。

### 第一次验收

1. 启动后拖动小布，松手后它应留在屏幕内。单击打开聊天，按 Esc 收起面板，右键打开菜单。
2. 打开“工作”，单击农田后收起面板。白天上班时小布会继续挥锄，其余时间按作息休息或睡觉。
3. 在聊天框输入草稿，单击右上角的减号，再左键单击任务栏右侧的小布图标。检查草稿与输入焦点。

聊天没有回复时，先查第 5 节的模型地址。登录或广场失败时，先查第 6 节的 `/health`。

## 2. 桌面端的代码入口

[desktop_pet.gd](desktop/scripts/pet/desktop_pet.gd) 负责桌面窗口和宠物交互。[pet_window.gd](desktop/scripts/ui/pet_window.gd) 在运行时组装页面。场景树里的 `PetBody` 承载宠物，`ChatUI/Panel` 承载主面板，迷你卡片单独挂在 `ChatUI` 层。

### 按改动找文件

以下路径相对于 `desktop/scripts/`。排查按钮行为时，先从 `PetWindow.setup()` 找到当前挂载的页面，再沿信号追踪处理函数。

| 要修改的内容 | 从这里开始 | 主要职责 |
| --- | --- | --- |
| 拖动、行走、菜单 | [pet/desktop_pet.gd](desktop/scripts/pet/desktop_pet.gd) | 输入分发、位置限制、窗口动作 |
| 内置宠物、表情与特效 | [pet/pet_art.gd](desktop/scripts/pet/pet_art.gd)、[pet_effects.gd](desktop/scripts/pet/pet_effects.gd) | 绘制身体、动作和短时反馈 |
| 页面导航与主题 | [ui/pet_window.gd](desktop/scripts/ui/pet_window.gd)、[buddy_ui.gd](desktop/scripts/ui/buddy_ui.gd) | 切页、控件样式、缩放 |
| 装扮与图片导入 | [ui/skin_wardrobe.gd](desktop/scripts/ui/skin_wardrobe.gd)、[skin_image.gd](desktop/scripts/pet/skin_image.gd) | 试穿、解码、裁剪、缩放 |
| 工作时钟与设置 | [ui/work_panel.gd](desktop/scripts/ui/work_panel.gd)、[work_editor.gd](desktop/scripts/ui/work_editor.gd) | 刷新、排班编辑、迷你卡片 |
| 聊天与在线广场 | [ui/chat_view.gd](desktop/scripts/ui/chat_view.gd)、[plaza_view.gd](desktop/scripts/ui/plaza_view.gd) | 本地对话与在线消息的界面 |

### 运行状态与本机数据

`project.godot` 注册五个自动加载节点。`GameManager` 保存全局状态并识别远程会话，`LLMManager` 处理模型请求，`NetworkManager` 管理 HTTP 与 WebSocket，`AuthManager` 管理登录，`SkinManager` 管理皮肤。

Windows 上可用 `Join-Path $env:APPDATA 'Godot\app_userdata\zzBuddy'` 定位默认用户目录。在 Godot 中用 `ProjectSettings.globalize_path("user://")` 核对实际路径。

| 相对 `user://` 的路径 | 内容 |
| --- | --- |
| `config.json`、`appearance.cfg` | 模型地址、提示词、字号与独立保存的主题标识 |
| `work.cfg` | 排班、薪资、发薪日、假期和金额隐藏状态 |
| `auth_config.json` | 勾选记住登录时保存的会话、有效期和服务器地址 |
| `skins_config.json`、`skins/custom/` | 选中的皮肤、自定义图片与描述文件 |

本机装扮接受静态 PNG、JPEG 和 WebP。文件上限 10 MiB，最长边 8192 像素，总像素上限 4096 × 4096。去掉透明边缘后，存储副本最长边为 512 像素。上传到服务端的宠物图片另有 5 MiB 上限。

## 3. 耕地动画与计薪

**小布按本地时间作息，收入按排班计算。** 每天 22:00 起到次日 07:00 前，小布优先蜷起睡觉。即使排班延续到 22:00 以后，工作时钟也会照常计薪。07:00 起按排班判断，工作时段可以耕地，上班前、午休、下班后和休息日坐下休息。

单击工作页的农田或右键小布选择“开始耕地”，都能开启持续模式。再次单击农田或选择“停止耕地”即可收锄。开关只控制动作。

| 模式 | 小布的动作 |
| --- | --- |
| 自动 `AUTO` | 每次启动时的默认模式。仅在作息为 `work` 且工作页或迷你卡片可见时挥锄。 |
| 持续 `CONTINUOUS` | 作息为 `work` 时，聊天或收起面板仍可挥锄。拖动或跳跃后恢复动作。休息或睡觉时收锄，回到 `work` 后自动继续。 |
| 停止 `STOPPED` | 本次运行内，重新打开卡片或次日开工都不会自动挥锄，直到手动开启。 |

### 从时间到画面

1. [work_clock.gd](desktop/scripts/work/work_clock.gd) 的 `snapshot(cfg, now, amount_hidden)` 分别返回计薪状态 `state`、桌宠作息 `routine`、挥锄速度 `tilling_speed` 及累计收入。晚班可能同时出现 `state = "working"` 和 `routine = "sleep"`。
2. [earnings_tracker.gd](desktop/scripts/work/earnings_tracker.gd) 的 `advance()` 比较相隔 1 到 3 秒的采样。首次打开只建立基线，时间回拨不重复发放，午休或下班时允许结算最后一秒。
3. [work_panel.gd](desktop/scripts/ui/work_panel.gd) 每秒刷新一次。`render_at()` 先发出 `routine_changed(routine, speed)`，所以收起面板后仍能切换作息。只有卡片可见时才计算收入增量、调用 `tick(working, coin, gain, routine)`。隐藏金额且薪资为正时，按工作时钟节拍出币并隐藏数字。
4. [desktop_pet.gd](desktop/scripts/pet/desktop_pet.gd) 的 `_sync_tilling()` 根据作息、模式和卡片可见性决定是否挥锄。自动与持续模式共用 `_farm_clock`，每帧累加 `delta * _tilling_speed`。`_farm_frame()` 以整数部分选择动作，以小数部分控制进度，再用 `set_loop_frame(elapsed, stroke)` 同步可见的田地。金币和金额独立刷新，挥锄次数不参与计薪。

### 调整挥锄速度与动作

月薪除以当月排班净工时，日薪除以每日净工时，得到以元为单位的时薪 `hourly_rate`。净工时扣除午休。金额可见且已填写时，每秒的动作拍数为 `0.75 + 0.95 * hourly_rate / (hourly_rate + 60)`。填 0 元时为 0.75 拍，时薪 60 元时为 1.225 拍。隐藏金额或留空时固定为 1.0 拍。

[tilling_motion.gd](desktop/scripts/pet/tilling_motion.gd) 的 `SEQUENCE` 按翻土 `DIG`、重锄 `HEAVY`、横耙 `RAKE`、双击 `DOUBLE` 的顺序循环，每拍一个动作。各动作在进度 0 和 1 共用触地点 `HIT = (77, 59)`，双击在进度 0.46 另触地一次，落在 `(61, 59)`。

[pet_tilling.gd](desktop/scripts/pet/pet_tilling.gd) 的 `swing()` 将锄柄位置和身体姿势联动。内置皮肤由 [pet_art.gd](desktop/scripts/pet/pet_art.gd) 的关节驱动，自定义静态图片整体倾斜和起落。翻土与落锄特效见 [tilling_effects.gd](desktop/scripts/pet/tilling_effects.gd)。

| 调整目标 | 入口 | 验收重点 |
| --- | --- | --- |
| 蓄力、腾空、落地 | `PetArt.till()`、`hoe_pose()`、`_trail()` | 两爪握住柄，拖影跟随刃口 |
| 泥土、幼苗、汗珠 | `pet_tilling.gd` 的 `_draw()`、`_spray()` | 土块回弹后消失，幼苗绕根部复位 |
| 作物、金币与金额 | `salary_farm.gd` 的 `_ground()`、`_payout()` | 两种卡片都遵循金额隐藏设置 |

农具与作物在 [farm_art.gd](desktop/scripts/ui/farm_art.gd)，昼夜底图与幼苗在 [farm_landscape.gd](desktop/scripts/ui/farm_landscape.gd)。

### 用演示排班导出画面

```powershell
$dir = Join-Path $env:TEMP ('zzbuddy-farm-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $dir | Out-Null
$previous = $env:ZZBUDDY_FARM_PREVIEW
$env:ZZBUDDY_FARM_PREVIEW = $dir
try {
    & $godot --path desktop --fixed-fps 30 --script res://tests/farm_test.gd
} finally { $env:ZZBUDDY_FARM_PREVIEW = $previous }
```

在图形桌面运行 [farm_test.gd](desktop/tests/farm_test.gd)，输出目录 `$dir` 中应有 120 张工作页帧（`frame-000.png` 至 `frame-119.png`）、120 张桌宠动作帧（`pet-000.png` 至 `pet-119.png`），以及 `mini.png`、`rest.png`、`sleep.png`。桌宠动作帧使用隐藏金额时的固定速度，4 秒覆盖完整一轮动作。加 `--headless` 时仅做逻辑检查。

## 4. Windows 窗口与任务栏

在 Windows 中，单击主面板右上角的 **×** 或减号，或按 **Alt+F4**，小布都会收进任务栏右侧的通知区域（系统托盘）。后台继续按排班计时。左键单击托盘中的小布图标可恢复原页面，找不到图标时请展开折叠区。要结束进程，右键小布并选择“退出 zzBuddy”。

| 操作 | 处理入口 | 期望结果 |
| --- | --- | --- |
| 按 Esc | `PetWindow.hide_window()` | 仅收起面板，桌宠仍显示，已固定的迷你卡片重新出现 |
| 单击主面板 × 或减号、按 Alt+F4 | `_minimize_to_tray()` | 隐藏窗口和普通任务栏按钮，保留托盘图标 |
| 用系统方式最小化 | Windows 窗口模式 | 保留普通任务栏按钮，单击该按钮可还原 |
| 左键单击托盘图标 | `_tray_pressed()` | 收起或显示小布，保留当前页面、草稿和耕地模式 |
| 右键选择“退出 zzBuddy” | `_action("quit")` | 结束进程，移除托盘图标 |

### 三个容易引入回归的地方

**焦点与关闭请求。** 主面板打开时允许输入。只显示桌宠或迷你卡片时，普通桌面模式使用 `WINDOW_FLAG_NO_FOCUS`。Windows 主窗口将 `auto_accept_quit` 设为 `false`，把 `close_requested` 连接到 `_minimize_to_tray()`。收进托盘时保留当前页面，避免执行通用的 `ui.hide_window()`。托盘不可用时回退到普通最小化。

**透明与穿透。** 保留 GL Compatibility、透明清屏色、`transparent_bg` 和原生透明窗口标志。`_update_passthrough()` 合并宠物与面板区域，拖动时才扩大到整窗。Windows 也按该多边形裁剪画面。新特效被切掉时，先检查可交互范围和 `bounds_changed` 信号。

**窗口状态。** [desktop_pet.gd](desktop/scripts/pet/desktop_pet.gd) 的 `_minimize_to_tray()` 通过 `buddy_tray.dll` 提供的 `BuddyTrayWindow` 隐藏 Windows 主窗口。原生实现见 [buddy_tray.c](desktop/native/windows/buddy_tray.c)，加载配置见 [buddy_tray.gdextension](desktop/native/windows/buddy_tray.gdextension)。收进托盘或普通最小化期间暂停桌宠的位置更新，工作时钟继续运行。恢复时调用 `ui.work.refresh()` 刷新作息和收入。无边框铺满时系统可能报告 `WINDOWED`，保留 `_maximized` 的布局记录。远程会话采用有边框、不透明窗口，入口在 [game_manager.gd](desktop/scripts/game_manager.gd) 和 `_configure_window()`。

### 回归步骤

```powershell
& $godot --path desktop --script res://tests/window_test.gd
```

[window_test.gd](desktop/tests/window_test.gd) 需要 Windows 图形桌面。它分别验证收进托盘和普通最小化，检查恢复后的窗口位置、输入焦点和草稿。无头运行会跳过此测试。

1. 在聊天框输入草稿，分别用 ×、减号、Alt+F4 收起窗口。每次确认普通任务栏按钮消失，单击托盘图标后能在原页面继续编辑草稿。
2. 开启持续耕地并固定迷你卡片。左键单击托盘图标两次，确认小布按当前作息恢复动作，卡片可点，空白桌面仍能穿透。
3. 在小窗口和铺满桌面两种布局下用系统方式最小化，从普通任务栏按钮还原。确认小布位置未跳动，透明区域没有变黑。
4. 按 Esc 确认只收起面板。最后右键小布选择“退出 zzBuddy”，确认进程和托盘图标均已消失。

## 5. 模型接入与聊天

**桌宠聊天直接请求模型服务。** Web 聊天由 Go 网关转发。两条路径各自配置地址和模型，因此一端能回复时，另一端仍可能配置错误。

| 调用方 | 默认地址与协议 | 模型或配置入口 |
| --- | --- | --- |
| 桌宠 Ollama | `http://localhost:11500/api/chat` | 默认 `qwen3:30b`，在“设置”中修改 |
| 桌宠 Mac · oMLX | 配置地址加 `/v1/chat/completions` | 读取本地 cc-omlx 配置 |
| Web 聊天 | `POST /api/llm/chat`，由 Go 网关转发 | 后端示例默认 `qwen2.5:7b` |

### 本地 Ollama

在一个终端启动 [start_ollama.bat](start_ollama.bat)，在另一终端检查模型列表。脚本使用 `%LOCALAPPDATA%\Programs\Ollama\ollama.exe`。若 11500 已有 Ollama 服务，直接执行第二行。

```powershell
.\start_ollama.bat
(Invoke-RestMethod 'http://127.0.0.1:11500/api/tags').models.name
```

在桌宠设置中填写基础地址 `http://127.0.0.1:11500` 和列表里实际存在的模型名。客户端会追加 `/api/chat`。启动脚本只启动服务，模型需另行准备。

本机 Go 服务的[示例配置](server/config/config.example.yaml)默认访问 `http://localhost:11434`。共用上面的服务时，在启动 Go 前设置 `$env:OLLAMA_BASE_URL = 'http://127.0.0.1:11500'`，并核对默认模型。容器默认使用 `http://host.docker.internal:11434`，需从容器确认目标端口可达。

### oMLX 与返回数据

[llm_manager.gd](desktop/scripts/llm/llm_manager.gd) 从 `%USERPROFILE%\.claude\settings-omlx.json` 的 `env` 读取地址、凭据和模型。更换服务后重新选择模型，确保地址与凭据来自同一份配置。模型列表通过 `/v1/models` 获取。

桌宠提示词约定模型在消息正文中返回以下结构。`_parse_content()` 会先去掉思考块和 Markdown 围栏，再尝试解析 JSON。

```json
{"text":"今天也辛苦啦！","emotion":"happy","action":"jump"}
```

[chat_view.gd](desktop/scripts/ui/chat_view.gd) 收到 `response_received` 后更新气泡并发出 `reaction`。有文字却没有动作时，检查 `emotion`、`action` 和 `DesktopPet._react()`。模型上下文仅保留最近 10 条成功对话消息，取消或失败的请求不会追加到历史。

## 6. Go 服务与数据库

后端使用 Go 1.22 或更高版本。常用开发方式是通过 Docker Compose 启动 PostgreSQL 15 和 Redis 7，在本机运行 Go 服务。模块路径仍为 `github.com/ccbuddy/server`。

### 初始化与启动

先准备 [server/.env.example](server/.env.example) 对应的本地配置。首次初始化数据卷前设置 `DB_PASSWORD`。若需要重启后保持登录，设置独立的 `JWT_SECRET`。已有 `.env` 时保留原文件。

```powershell
Set-Location .\server
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
# 编辑 .env 后再启动数据库
docker compose up -d postgres redis
docker compose ps
# 等 postgres 显示 healthy 后启动 Go 服务
go run ./cmd/server
```

另开终端运行 `curl.exe -i http://127.0.0.1:3001/health`。返回 `200` 和 `{"status":"ok"}` 说明 PostgreSQL 可用。若启动时连库失败，服务会固定使用降级路由。数据库就绪后重启 Go，再检查健康状态。

如需用容器运行后端，在 `server/` 执行 `docker compose up -d --build` 启动数据库、缓存和后端。Web 仍单独启动。避免本机 Go 进程与容器同时占用 3001。

### 配置从哪里生效

[main.go](server/cmd/server/main.go) 加载工作目录下的 `.env`，已有进程环境变量优先。[config_loader.go](server/cmd/server/config_loader.go) 读取 `config/config.yaml`，文件缺失时才回退到 `config/config.example.yaml`。常规变量只替换 YAML 中的占位符，非空 `JWT_SECRET` 会额外覆盖配置。

[Compose 配置](server/docker-compose.yaml) 将 PostgreSQL 与 Redis 分别映射到本机 5432 和 6379。容器化后端依赖两者健康。当前 Go 入口直接连接 PostgreSQL，`/health` 也只检查数据库。

### 迁移与管理员

- 新数据卷初始化时执行 [001](server/migrations/001_init.up.sql)、[003](server/migrations/003_add_role_column.sql)、[004](server/migrations/004_add_pet_image.sql)。已有卷先备份，再按顺序补缺失的迁移。修改 `.env` 不会重设既有数据库密码。
- 需要管理员时，在 `server/` 给 `ADMIN_PASSWORD` 设置 12 到 72 字节的值，运行 `go run ./cmd/seed`。它通过 `DB_*` 变量连接数据库，仅在缺失时创建 `admin@zzbuddy.local`，保留已有账号的角色和密码。
- 开发接口从 [router.go](server/internal/api/router.go) 定位路由，再查 `internal/api/handler/`、`internal/service/` 和 `internal/repository/postgres/`。更多请求示例见[后端说明](server/README.md)。

## 7. Web、登录与实时通信

[Web 项目](server/web/README.md) 使用 Next.js 16.2.1、React 19、TypeScript 5 和 Tailwind CSS 4。准备 Node.js 20.9 及以上版本和 npm。以下命令适用于新检出的项目，`npm.cmd ci` 会按锁文件重新安装依赖。

```powershell
Set-Location .\server\web
npm.cmd ci
npm.cmd run dev
```

打开 `http://localhost:3000`。页面位于 [src/app/](server/web/src/app)，会话和主题状态位于 [src/contexts/](server/web/src/contexts)。修改 Next.js 代码前按 [AGENTS.md](server/web/AGENTS.md) 查阅本机 `node_modules/next/dist/docs/` 中的对应章节。

### 地址与会话

| 配置或入口 | 默认行为 |
| --- | --- |
| `NEXT_PUBLIC_API_URL` | `http://localhost:3001/api`，保留末尾的 `/api` |
| `NEXT_PUBLIC_WS_URL` | 从 API 地址推导协议和主机，路径替换为 `/ws` |
| `CORS_ALLOWED_ORIGINS` | 服务端以逗号分隔允许的来源，HTTP 和 WebSocket 共用 |

在启动开发服务或构建前配置公开地址。反向代理使用子路径时显式填写 WebSocket 地址。[api.ts](server/web/src/lib/api.ts) 处理 API 地址和会话，[websocket.ts](server/web/src/lib/websocket.ts) 管理实时连接。桌宠通过 [network_manager.gd](desktop/scripts/network/network_manager.gd) 的 `set_server_base()` 同步生成两种地址。

### 用一个账号验证链路

1. 在 Web 注册并登录。受保护的 HTTP 请求使用 `Authorization: Bearer <token>`。检查 `GET /api/auth/me`，确认当前会话可用。
2. `GET /api/pet` 返回 404 时检查是否已领养。通过 `POST /api/pet` 创建后再查询，重复领养会返回 409。
3. 打开广场，检查 `/ws` 握手和 `plaza:join` 事件。桌宠用 Bearer 请求头，浏览器用 `token` 查询参数。分享日志前移除令牌和完整握手 URL。

### 房间成员与实时订阅

当前 [Web 房间页](server/web/src/app/rooms/page.tsx) 通过 REST 加入房间。开发实时聊天时，先调用 `POST /api/rooms/:id/join`，私有房间需要密码，再通过已认证的 WebSocket 发送以下消息，把示例值替换为房间 UUID。

```json
{"type":"room:join","payload":{"room_id":"<房间 UUID>"}}
```

`room:leave` 只退订实时消息。退出成员关系使用 `POST /api/rooms/:id/leave`。权限与消息处理见 [handlers.go](server/internal/ws/handlers.go)。

## 8. 测试与联调排查

### 桌面端回归

在单独的 PowerShell 窗口按第 1 节设置 `$godot`。以下命令用临时目录隔离个人配置，测试后关闭该终端。`motion_test.gd` 和 `farm_test.gd` 均按每秒 30 帧运行。后者用模拟时间覆盖四种耕地动作、速度与隐私、午休和跨日睡眠。网络测试使用本机临时端口，检查末尾有 `PASS desktop network and plaza`。

```powershell
$env:APPDATA = Join-Path $env:TEMP ('zzbuddy-test-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $env:APPDATA | Out-Null
$cases = 'work_clock','earnings_tracker','work_ui','farm','ui','theme','motion'
$opts = '--headless','--path','desktop','--fixed-fps','30','--quit-after','600'
foreach ($case in $cases) {
    $test = "res://tests/" + $case + "_test.gd"
    $log = & $godot @opts --script $test 2>&1
    $log
    if ($LASTEXITCODE -ne 0 -or !($log -match '^PASS ') -or $log -match 'ERROR:') {
        throw "Failed: $case"
    }
}
& $godot --headless --path desktop --script res://tests/network_test.gd
```

| 修改范围 | 进一步检查 |
| --- | --- |
| 窗口、输入或多屏布局 | 按第 4 节运行 `window_test.gd`，再人工验收任务栏和托盘 |
| 皮肤存储、上传和删除 | [skin_import_test.gd](desktop/tests/skin_import_test.gd) 和 [skin_ui_test.gd](desktop/tests/skin_ui_test.gd) 各用 TEMP 下全新的用户目录，并设置 `ZZBUDDY_TEST_SKINS=1` |
| 接入真实模型 | [omlx_live_test.gd](desktop/tests/omlx_live_test.gd) 会向配置的服务发送固定问候，仅在需要真实联调时运行 |

### 后端与 Web

```powershell
Set-Location .\server
go build ./...
go vet ./...
go test ./...
Set-Location .\web
npm.cmd test
npm.cmd run lint
npm.cmd run build
```

Go 数据库集成测试默认跳过。若设置 `ZZBUDDY_TEST_DSN`，只连接授予建库权限的隔离测试实例，[测试辅助代码](server/internal/testdb/testdb.go) 会创建和删除临时数据库。Web 客户端测试使用模拟请求，可单独运行。

### Windows 联合启动

准备好数据库、Web 依赖和 PATH 中的 `air.exe` 后，从根目录执行 [start_all.bat](start_all.bat)。脚本依次尝试启动 Ollama、Go、Web 和 Godot。它使用预设的 Godot 与 Ollama 路径，端口已占用时跳过对应服务。出现 503 警告时回到第 6 节检查数据库。

[status_all.bat](status_all.bat) 只检查端口与 `godot.exe` 进程，无法判断独立导出的桌宠是否运行。[stop_all.bat](stop_all.bat) 只停止本仓库与当前会话匹配的启动器进程树。手动启动的服务和 Docker 容器需分别管理。

## 9. 打包与交付 Windows 版本

导出预设见 [desktop/export_presets.cfg](desktop/export_presets.cfg)。第一次导出前先按第 1 节导入资源。常规包适合直接使用配套导出模板的开发环境，精简包适合需要控制体积的 Windows x64 分发。

### 常规包

在 Godot 中安装与编辑器版本对应的 Windows 导出模板。仓库已提供 `desktop/native/windows/buddy_tray.dll`，Godot 导出时自动将它复制到可执行文件所在目录。以下命令把程序导出到独立路径，避免覆盖已在使用的默认文件。

```powershell
$dir = Join-Path $PWD 'desktop\build\windows'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$exe = Join-Path $dir 'zzBuddy-dev.exe'
& $godot --headless --path desktop --export-release 'Windows Desktop' $exe
```

如果修改了托盘扩展的 C 源码，请在导出前重新编译。关闭正在加载该 DLL 的应用和编辑器，准备 Godot 4.6.1 与 MinGW-w64 x64 GCC，从仓库根目录运行 [build.ps1](desktop/native/windows/build.ps1)。

```powershell
.\desktop\native\windows\build.ps1 -Godot $godot -Gcc gcc.exe
```

### 精简包

[build-compact.ps1](desktop/tools/build-compact.ps1) 校验 Godot 4.6.1 stable，复用 `desktop/build/templates/` 中的 `zzBuddy-4.6.1-x86_64.exe`、`Godot-LICENSE.txt` 和 `Godot-COPYRIGHT.txt`。构建目录被 Git 忽略，新检出的工作区通常没有这些文件。

首次构建需要 MSVC、Python、SCons 和 Godot 4.6.1 stable 源码。将示例路径替换为包含 `version.py` 的实际源码目录。已有模板和许可文件时跳过本步。

```powershell
$src = 'D:\src\godot-4.6.1-stable'
.\desktop\tools\build-compact.ps1 -Godot $godot -GodotSource $src -BuildLabel first
```

日常迭代直接指定构建标签。目标程序正在运行时换一个未使用的标签，以便并排验证。

```powershell
.\desktop\tools\build-compact.ps1 -Godot $godot -BuildLabel dev
```

上例输出到 `desktop/build/windows/compact-dev/`。其中有 `zzBuddy.exe`、`buddy_tray.dll`、两份许可说明和 `zzBuddy-win64.zip`。额外传入 `-SevenZip` 和本机 `7z.exe` 路径可生成并校验 `.7z` 包。

### 交付前检查

- 将压缩包完整解压到新目录，确保 `buddy_tray.dll` 与 `zzBuddy.exe` 位于同一目录。运行后检查收进托盘与恢复显示、透明背景、拖动、输入焦点和普通最小化。
- 分别在浅色和深色主题下检查主面板及迷你模式，确认隐藏金额后两处都没有数字弹出。
- 仅分发主程序、`buddy_tray.dll` 及两份许可文件。检查包中未包含 `.env`、登录令牌、薪资配置、自定义皮肤和测试录屏。
