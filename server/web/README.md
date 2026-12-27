# zzBuddy Web Frontend

Next.js 16 前端应用，支持 React 19 和 Tailwind CSS 4。

## 开发环境

### 前置要求

- Node.js 20.9+
- npm / yarn / pnpm / bun

### 安装依赖

```bash
npm install
```

### 启动开发服务器

```bash
npm run dev
```

访问 http://localhost:3000

### 其他命令

```bash
npm run build    # 构建生产版本
npm run start    # 启动生产服务器
npm run lint     # 代码检查
npm test         # API 客户端、登录会话和 WebSocket 回归测试
```

## 技术栈

- **框架**: Next.js 16.2.1 (Turbopack)
- **UI**: React 19.2.4
- **样式**: Tailwind CSS 4
- **语言**: TypeScript 5

## 项目结构

```
web/
├── src/app/       # Next.js App Router
├── src/components/ # React 组件
├── src/lib/       # REST 和 WebSocket 客户端
├── public/        # 静态资源
└── package.json
```

## 后端 API

默认连接 `http://localhost:3001/api` 和 `ws://localhost:3001/ws`。部署到其他地址时，在构建前设置 `NEXT_PUBLIC_API_URL` 和 `NEXT_PUBLIC_WS_URL`。字体通过 npm 安装，构建时无需访问 Google Fonts。

## 相关链接

- [Next.js 文档](https://nextjs.org/docs)
- [React 文档](https://react.dev)
- [Tailwind CSS 文档](https://tailwindcss.com/docs)
