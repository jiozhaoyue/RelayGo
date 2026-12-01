# RECOVER.md — RelayGo 恢复说明

## 这是什么

RelayGo 是一个基于 Cloudflare Workers + KV 的 Telegram 私聊转发机器人（Serverless，无常驻服务器）：把用户私聊消息按「一人一话题」映射到群组 Topic，管理员在群内回复即回传用户，同时带人机验证、联合封禁、自定义欢迎语、自动回复与广播能力。本仓是 5 仓体系中的第②仓，也是唯一带 fork/upstream 双 remote 的既有仓。

## 从零恢复

1. **克隆仓库**（origin 地址来自 `git remote get-url origin`）：

   ```bash
   git clone https://github.com/jiozhaoyue/RelayGo.git
   cd RelayGo
   ```

2. **准备前置资源**：
   - 向 `@BotFather` 创建机器人（关闭 `Group Privacy`），拿到 `BOT_TOKEN`；
   - 建一个开启了 Topics（话题模式）的群组；
   - 注册 Cloudflare 账号，在 `Workers KV` 创建命名空间（文档示例名 `relaygokv`）；
   - 准备一个托管在 Cloudflare 的自有域名作 webhook 地址（`*.workers.dev` 会因 TLS 证书问题收不到消息）。

3. **填本地配置**：把公开模板复制为本地密钥文件（该文件已被 `.gitignore` 排除）：

   ```bash
   cp secrets.example secrets.env
   # 编辑 secrets.env：CLOUDFLARE_API_TOKEN / BOT_TOKEN / OWNER_ID / CUSTOM_DOMAIN / WEBHOOK_SECRET
   ```

4. **部署**（无需安装项目依赖，脚本用 `npx wrangler` 自动拉取 CLI）：

   ```bash
   bash deploy.sh
   ```

   `deploy.sh` 会从 `wrangler.toml` 生成 `wrangler.local.toml`（回填真实 KV id、域名路由），再用它执行 `wrangler deploy`、注入 Worker Secrets、调用 `setWebhook`（带 `secret_token`）并做健康检查。需要手动执行时等价命令为：

   ```bash
   npx wrangler deploy -c wrangler.local.toml
   ```

   CI/CD 场景在 GitHub Actions / Environment Secrets 里配置同名项，push 到 `main` 即自动部署，失败自动 `wrangler rollback`。

## 不入库的内容及获取方式

| 被 `.gitignore` 排除 | 原因 | 重新获取方式 |
|---|---|---|
| `secrets.env` | 含 Cloudflare API Token、Bot Token、管理员 UID、域名等真实凭据 | 从 `secrets.example` 复制后自行填写；凭据丢失只能重新申请 |
| `wrangler.local.toml` | 含真实 KV namespace id、自定义域名路由 | 由 `bash deploy.sh` 从 `wrangler.toml` 自动生成，勿手工提交 |
| `node_modules/` | 依赖包可由包管理器重装 | 本仓为纯 Workers 单文件，脚本用 `npx --yes wrangler` 按需拉取 |
| `.wrangler/` | Wrangler 本地缓存/模拟状态 | 首次运行 wrangler 自动重建 |
| `*.backup` / `*.backup.*` / `*.backup*` | 本地备份文件，非源码 | 从本地备份或上游历史恢复 |

## 需要自备的凭据

- `BOT_TOKEN`：Telegram `@BotFather`（`/newbot` 创建，`/mybots` 查看）。
- `OWNER_ID`：管理员 Telegram 数字 UID，可向 `@getidsbot` 获取。
- `CLOUDFLARE_API_TOKEN`：Cloudflare Dashboard → Profile → API Tokens → Create Token → Custom token，权限需含 `Workers Scripts:Edit` + `Workers KV Storage:Edit`。
- `CUSTOM_DOMAIN`：自有域名并托管到该 Cloudflare 账号（webhook 必需）。
- `WEBHOOK_SECRET`：webhook 验签密钥，仅 `A-Za-z0-9_-`，可用 `openssl rand -hex 32` 生成。
- KV namespace id：Cloudflare Dashboard → Storage & databases → Workers KV 创建后获得，写入本地配置（勿写公开 `wrangler.toml`）。
- CI 多实例还需 GitHub 仓库级 / Environment secrets：`WORKER_NAME`、`KV_NAMESPACE_ID`、`CUSTOM_DOMAIN`、`WEBHOOK_SECRET`、`TG_BOT_TOKEN`、`TG_OWNER_ID` 及 `CLOUDFLARE_API_TOKEN`。

## 本仓刻意不存的东西

- 任何真实 Token、API Key、KV/D1/R2 真实 ID、自定义域名路由：公开模板 `wrangler.toml` 只保留占位/注释，真实值只在本地 `secrets.env` 与 `wrangler.local.toml`。
- 依赖包（`node_modules/`）、Wrangler 本地缓存（`.wrangler/`）、本地备份文件：均可随时重新拉取或生成，明确不做备份、不入库。
- 构建产物与部署中间产物：由 CI 现场生成，不入库。
