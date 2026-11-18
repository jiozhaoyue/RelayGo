# RelayGo - 轻松创建 Telegram 私聊机器人

## 🔥 项目简介

RelayGo 是新一代 Telegram 私聊机器人，支持人机验证、联合封禁、自定义欢迎消息和自动回复等多个功能。

机器人采用 Serverless 架构，无需服务器即可部署，简单而强大！部署教程请查看 [DEPLOY.md](https://github.com/abcxyz-123456/RelayGo/blob/main/DEPLOY.md) 。

**喜欢的话给个 Star 支持一下吧！**

## ✨ 功能特性

### 私聊转发

- 自动将用户私聊消息转发到群组话题（Topics）
- 一人一个独立话题，互不干扰
- 管理员可在群内直接回复用户
- 支持 `/ping` 指令即时探测网络延迟与存活状态

### 联合封禁

- 接入中心化封禁系统
- 多机器人共享黑名单
- 恶意用户一次封禁，全网拦截

### 人机验证

- 本地验证模式支持：算数验证、贴纸验证。
- 开启联合封禁后使用 Turnstile 人机验证
- 有效防止垃圾消息

### 自定义欢迎消息

- 自定义用户首次收到的消息
- 支持设置欢迎消息按钮

### 设置自动回复

- 用户发言自动回复自定义内容
- 每 10 分钟仅触发一次，避免刷屏

### 发布广播

- 批量向所有用户发送通知
- 自动跳过封禁用户

### 手动封禁/解封

- 管理员手动封禁/解封用户
- 支持群内或私聊操作
- 黑名单在本地，即时生效

### Serverless 架构

- 无需购买服务器
- 无需独立数据库
- 免费额度即可支持中小规模长期运行

## 🧠 工作原理

RelayGo 基于 Telegram Topics 机制实现「私聊 → 群组话题」的消息桥接：

```text
用户私聊
   ↓
群组 Topic（独立会话）
   ↓
管理员回复
   ↓
自动回传用户
```


每个用户对应一个独立话题，实现类似客服系统的体验。

## 🚀 适用场景

适合：
- 客服机器人
- 匿名投稿机器人
- 私聊中转机器人
- 反馈收集机器人
- 社群接待机器人

## 🔒 自定义域名（必需）与安全加固

部署本机器人时，请务必了解以下几点（详细说明见 [DEPLOY.md](https://github.com/abcxyz-123456/RelayGo/blob/main/DEPLOY.md) ）：

- **必须使用自有域名**：Telegram 服务器对 `*.workers.dev` 域名存在 TLS 证书验证失败问题，直接把 webhook 指向 workers.dev 域名会导致用户消息无法送达。请准备一个自有域名（如 `bot.example.com`）并托管到 Cloudflare，在 `secrets.env` 中填写 `CUSTOM_DOMAIN`，一键部署脚本会自动完成域名路由绑定与 webhook 设置。
- **建议设置 `WEBHOOK_SECRET`**：用于校验 webhook 请求确实来自 Telegram 服务器，防止伪造请求。设置后，部署脚本会自动在 `setWebhook` 时携带 `secret_token` 参数。
- **本地配置与公开模板分离**：仓库中的 `wrangler.toml` 是干净的公开模板；真实部署配置（KV id、自定义域名路由等）由 `deploy.sh` 自动生成到 `wrangler.local.toml`。该文件与 `secrets.env` 均已被 `.gitignore` 排除，永远不会提交到仓库。

## 🔄 CI/CD：上游自动同步与多实例部署

本 fork 内置三套 GitHub Actions（`.github/workflows/`），实现"上游更新 → fork → 线上实例"的无人值守流水线：

### sync-upstream（上游同步）

- 每 6 小时定时（可手动触发）从上游拉取 main：
  - 能快进或可自动合并 → 直接推送到 fork 的 `main`
  - 存在合并冲突 → 自动把上游提交推为 `sync/*` 分支并开 PR，人工解决后合并
- 手动触发时可选 `pr` 模式：只开 PR 不直接推送（最保守的审查优先策略）

### deploy / deploy-bot2（自动部署）

- 监听 `main` 的 push（含同步工作流带来的更新），自动：
  1. 用仓库 secrets 现场生成部署配置（真实 Worker 名 / KV id / 自定义域名永不入库）
  2. `wrangler deploy` 部署 + 同步 Worker Secrets（`BOT_TOKEN` / `OWNER_ID` / `WEBHOOK_SECRET`）
  3. `setWebhook`（带 `secret_token` 验签）
  4. 冒烟测试（Worker 根路径健康检查）
  5. 失败自动 `wrangler rollback` 回滚上一版本，并通过 Telegram 通知管理员

### 多实例扩展

每个实例 = 一个独立 Worker + 独立 KV 命名空间 + 独立自定义域名 + 独立 Bot Token。新增实例只需三步：

1. 创建 GitHub Environment（如 `bot3`），写入 `WORKER_NAME`、`KV_NAMESPACE_ID`、`CUSTOM_DOMAIN`、`WEBHOOK_SECRET`、`TG_BOT_TOKEN`、`TG_OWNER_ID` 六个 environment secrets（`CLOUDFLARE_API_TOKEN` 可复用仓库级）
2. 复制 `deploy-bot2.yml` 为 `deploy-bot3.yml`，把 `environment:` 改为 `bot3`
3. 推送即部署

### secrets 安全边界

- 第三方 PR 不会获得任何 secrets（工作流只监听 `push` / `schedule`，不监听 `pull_request`）
- 仓库级与 environment 级 secrets 全部加密，仅 Actions 运行时可见

## 🛠 技术栈

- JavaScript
- Telegram Bot Api
- Cloudflare Workers + KV

## 📜 许可证

本项目采用 [GPL-3.0](https://github.com/abcxyz-123456/RelayGo/blob/main/LICENSE) 开源协议。欢迎 Fork / PR / Issue。
