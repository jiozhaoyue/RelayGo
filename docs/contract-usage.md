# RelayGo 接入第⑤仓契约说明

> status: 已完成（文档交付，未改任何现网业务代码）
> evidence_level: 现网文件逐行实读 + git 实测；契约引用均以总契约为准
> gaps: RelayGo 当前 `git tag -l` 为空（版本锁定三元组为契约要求，尚未落地）；现网中心端点仍指向旧中心，契约 `/v1/...` 端点尚未实际接入；本任务只写本文档，未改 worker.js
> 证据清单: `worker.js:9-14,233-268,299-318,388-414,417-543,1108-1163,1237-1258`；`wrangler.toml:1-9`；`deploy.sh:4-9,19-24,82-87,130-145,152-167,169-190`；`.github/workflows/sync-upstream.yml:1-8,30-37,42-47,56-61,64-84,86-99,101-107`；`.gitignore:9-10`；`README.md:93-124`；契约 `5仓施工总契约.md:76-80,121-129`；⑤仓 `contract/cross-bot-api.openapi.yaml:7-9,33,61,87,127,166,206`；`contract/config.schema.json:22-33,65-77,319,357,391-418`；git 实测 `git remote -v` / `git tag -l` / `wc -l worker.js`

---

## 1. RelayGo 现状

### 1.1 单文件 Worker

- 运行时唯一入口是单文件 `worker.js`，由 `wrangler.toml:2` 的 `main = "worker.js"` 指定；实读 `wc -l worker.js` = **1350 行**（68,567 字节），与总契约 `:122`「已有 `worker.js`（1350 行）」一致。
- 导出入口为 `export default { async fetch(request, env, ctx) }`（`worker.js:388-414`）；webhook 路径判定在 `worker.js:396`，POST `/webhook` 交由 `handleUpdate`（`worker.js:417`）处理。
- 全局工具层集中在同一文件：消息文本提取 `worker.js:51-66`、回复前缀与实体偏移 `worker.js:90-135`、Telegram 请求封装 `tgRequest` `worker.js:218-231`、错误上报 `worker.js:320-328`。

### 1.2 KV 存储

- 公开模板 `wrangler.toml:5-9` 只给出 `[[kv_namespaces]]` 注释样例（`binding = "KV"`，`id = "<YOUR_KV_NAMESPACE_ID>"`），真实 id 不入公开模板。
- 真实 KV 绑定由 `deploy.sh` 生成并回填到被忽略的 `wrangler.local.toml`：`deploy.sh:82-87` 从模板生成，`deploy.sh:130-145` 把 KV id 写回 `binding = "KV"`（`:141`）。
- worker.js 全程用 `env.KV.get / put / delete / list` 读写，无外部数据库。典型位置：
  - 话题映射清理 `worker.js:279-297`（`user:${id}` / `thread:${id}`）
  - 欢迎语与按钮 `worker.js:374-386`（`config:welcome_msg` / `config:welcome_buttons`）
  - 群组与 bot 身份 `worker.js:454,458`（`config:group_id` / `config:bot_username`）
  - 联合封禁开关 `worker.js:702-708`（`config:union_ban`）、验证模式 `worker.js:716-719`（`config:verify_mode`）
  - 封禁缓存 `worker.js:1149-1158`（`gban:${id}`，TTL `CACHE_TTL_BAN_CHECK` 见 `worker.js:14`）
  - 广播状态与草稿 `worker.js:652-694`、会话 `worker.js:1172-1198`（`session:${id}`，TTL 600s）

### 1.3 绑定的命令列表（实数，来自 worker.js）

「绑定」指通过 Telegram `setMyCommands` 注册的命令，集中在 `setupBotCommands`（`worker.js:233-268`），按作用域三组：

| 作用域 | 命令 | 注册行号 |
|---|---|---|
| 普通用户私聊 `all_private_chats`（`:242`） | `/start` | `worker.js:239` |
| 普通用户私聊 | `/ping` | `worker.js:240` |
| 群管理员 `all_chat_administrators`（`:252`） | `/ping` | `worker.js:248` |
| 群管理员 | `/ban` | `worker.js:249` |
| 群管理员 | `/unban` | `worker.js:250` |
| 所有者私聊 `chat`（`:262`，条件见 `:256`） | `/menu` | `worker.js:259` |
| 所有者私聊 | `/ping` | `worker.js:260` |

注册动作的实际调用：`worker.js:237`（用户组）、`worker.js:246`（管理组）、`worker.js:257`（所有者组）。同步触发点：`worker.js:461`（自动绑定）、`worker.js:509`（`/bind`）、`worker.js:746`（面板刷新）、`worker.js:766`（`ensureCommandsSynced`）、`worker.js:779`（`/sync`）。

命令的实际处理分支（与注册表对应、并含注册外的扩展命令）：`/bind` `worker.js:477-521`；`/sync` `/sync_commands` `worker.js:778`；`/start` `worker.js:785`；`/ping` `worker.js:790,1044,1132`；`/menu` `worker.js:795`；`/cancel` `/bcancel` `worker.js:801`；`/confirm` `worker.js:864`；`/broadcast` `worker.js:938`；`/bcontinue` `worker.js:961`；`/ban` `/unban` `worker.js:977,996,1070,1078`；`/welcome` `worker.js:1014`；`/welbtn` `worker.js:1019`；`/reply` `worker.js:1026,1031`。

---

## 2. 引用的契约（唯一真源在第⑤仓）

契约三件套在⑤仓 `TG-Center/contract/` 已实读存在（目录实测：`config.schema.json`、`capability-manifest.json`、`cross-bot-api.openapi.yaml`、`schema-migrations/`），其「唯一一份」地位由总契约 `:78` 与骨架 `:181-185` 钉死。RelayGo 只引用、不存放副本。

| 契约文件 | 第⑤仓位置 | 已实读要点（文件:行号） | 对 RelayGo 的用途 |
|---|---|---|---|
| `config.schema.json` | `TG-Center/contract/config.schema.json` | 顶层 `additionalProperties: false` `:22`；顶层键 `ocr` `:26`、`instances` `:31`、`notify` `:32`、`bioHit` `:33`；域定义 `ocr` `:45`、`instances` `:65`、`notify` `:73`、`bioHit` `:77`；实例内 `transport` `:391`、`capabilities` `:395`、`ownership` `:404`、`manifest_version` `:408`，必填约束 `:415-418` | 替代 `worker.js` 中散落在 KV 的配置项（`config:union_ban` `:702`、`config:verify_mode` `:716`、`config:welcome_msg` `:376`、`config:auto_reply_msg` `:1033` 等），读⑤仓中心下发的配置 |
| `capability-manifest.json` | `TG-Center/contract/capability-manifest.json` | 与总契约 `:27` 的 51 能力数对齐（总契约 `:183`） | 判定本 bot 具备哪些能力，避免各仓自写能力清单 |
| `cross-bot-api.openapi.yaml` | `TG-Center/contract/cross-bot-api.openapi.yaml` | 版本 `1.0.0` `:9`；端点 `/v1/config/schema` `:33`（`getConfigSchema` `:43`）、`/v1/capability-manifest` `:61`、`/v1/federation/propose` `:87`、`/v1/federation/co-sign` `:127`、`/v1/federation/bans` `:166`、`/v1/federation/health` `:206` | 联合封禁与公共配置读取的端点定义，供 `callCentralApi` 替换旧地址 |

总契约对应条款：R7 分发 `:76-80`（共享包 subtree/tag 起步 `:77`；三件套唯一一份在⑤仓 `:78`；AI 上下文单一真源 + 指针 `:80`）；②仓骨架 `:121-129`（`worker.js` 现有、不改业务逻辑、仅按需接中心 API `:125`；`docs/` 补契约引用说明 `:128`）。

---

## 3. 引用方式（契约 R7-1）

- 采用 **git subtree / tag** 起步，registry 后期补（总契约 `:77`）；RelayGo **不存契约副本**（总契约 `:78`「唯一一份在第⑤仓」）。
- git 实测：RelayGo 现有两个 remote —— `origin = https://github.com/jiozhaoyue/RelayGo.git`、`upstream = https://github.com/abcxyz-123456/RelayGo.git`（`git remote -v`），当前分支 `main`（HEAD `8d749b6 fix(ci): 修复同步工作流冲突转 PR 与部署触发链`）。因此契约 subtree/tag 只能作为**新增远端引用**，不得改动 fork/upstream 双 remote 拓扑（总契约 `:41`「保持既有 `.git` 与 fork/upstream 双 remote」）。
- 推荐落地形态（本任务只写文档，未执行）：在 RelayGo 增加指向⑤仓的只读引用并锁定 tag；运行时通过 `cross-bot-api.openapi.yaml` 定义的 `/v1/config/schema`、`/v1/capability-manifest` 端点获取内容（端点行号见 §2），不在本仓抄写 JSON/YAML 正文。
- AI 上下文按总契约 `:80` 用「单一真源 + 指针」：`AGENTS.md` 只放指针，通用规则留在 `.trellis/spec/`（本任务不写 AGENTS.md，属其它路范围）。

---

## 4. 具体接入点（worker.js 行号）

现网已有中心 API 封装，接入应**复用**它而不新增平行实现：

- 中心地址常量 `CENTRAL_API_URL`（`worker.js:10`）、中心 bot 名 `worker.js:11`、webapp 名 `worker.js:12`、缓存 TTL `worker.js:14`。
- 中心调用封装 `callCentralApi(endpoint, payload)`：`worker.js:299-318`（URL 拼接 `:302`、POST + JSON `:305-308`、失败返回 null `:309-317`）——这是把端点切到⑤仓 `/v1/...` 的**唯一改动点**（仅改常量/端点字符串，不改业务逻辑）。
- 现有两处中心调用：`worker.js:1154` 调 `/check_ban`（联合封禁检查，上下文 `:1147-1163`）；`worker.js:1244` 调 `/check_verify_temp`（验证刷新，上下文 `:1237-1258`）。

**建议做法（在处理函数里增加一次 fetch 中心端点）**：

1. 主入口 `fetch`（`worker.js:388-414`）在 webhook 分支判定 `:396` 之后、`ctx.waitUntil(handleUpdate(...))` `:405` 之前/之内，增加一次对 `/v1/config/schema`（openapi `:33`）或 `/v1/capability-manifest`（openapi `:61`）的 `fetch`，用 `ctx.waitUntil` 挂到后台，不阻塞 `jsonResponse({ ok: true })` `:406` 的即时返回。此新增调用走 `callCentralApi`（`worker.js:300`）即可复用错误吞噬与 JSON 解析，保持免费档低延迟（契约 `:58` 的 10ms CPU / P95 ≤ 8ms 目标）。
2. 若只做封禁互通，最小接入是把 `worker.js:1154` 的 `/check_ban` 端点字符串改为⑤仓对应端点（`/v1/federation/bans` openapi `:166` 或 health `:206` 视契约实际语义），并把 `worker.js:10` 的常量指向中心服务地址；缓存策略沿用 `worker.js:1149-1158`（KV `gban:` + TTL `:14`）与内存缓存 `worker.js:25-35`。
3. 封禁上报方向可复用 `worker.js:977-1012`（`/ban` `/unban`）与 `worker.js:1070-1084`（话题内封禁）的写路径，在处理函数里追加一次对 `/v1/federation/propose`（openapi `:87`）的 fetch；`handleUnionRefresh` `worker.js:1237-1258` 是刷新缓存的中心拉取点。
4. **边界**：以上仅为「追加调用 / 改端点字符串」的接入位建议；总契约 `:125` 与任务书要求不改 worker.js 业务逻辑，本任务未对 `worker.js` 做任何修改（实读 1350 行保持不变）。

---

## 5. 部署方式（RelayGo 自有链路）

- **本地一键部署**：`deploy.sh` —— 读凭据 `:56-72`、校验 bot `:74-78`、生成/复用本地配置 `:82-87`、Cloudflare 认证 `:89-96`、KV 命名空间解析 `:98-128`、KV id 回填 `:130-145`、`wrangler deploy` `:152-157`、写 secrets `:159-167`、setWebhook `:169-190`。公开模板 `wrangler.toml` 全程不改（`deploy.sh:5,23,39,130`）。
- **CI/CD 三套 workflow**（`README.md:93-124`）：`deploy.yml`、`deploy-bot2.yml` 监听 main push 自动部署（`:104-111`）；`sync-upstream.yml` 负责上游同步（`:97-103`）。
- **sync-upstream 方向 = upstream → origin**（逐行实证）：
  - 上游常量 `UPSTREAM_REPO=https://github.com/abcxyz-123456/RelayGo.git`（`.github/workflows/sync-upstream.yml:34`）；
  - 添加并抓取 `git remote add upstream` `:46`、`git fetch upstream main` `:47`；
  - 快进合并 `git merge --ff-only upstream/main` `:60` → `git push origin main` `:61`；
  - 分叉合并 `:70-73`（`git push origin main` `:72`）；
  - 冲突/PR 模式把上游推为分支 `git push origin "upstream/main:refs/heads/${BRANCH}"` `:77`、`:93`；
  - 同步成功后显式触发部署 `gh workflow run deploy.yml` `:106`、`deploy-bot2.yml` `:107`；
  - 定时每 6 小时 `:10-11`，手动 `pr` 模式 `:12-19`。
- 契约要求配合：CDN 仅可选增强且必须离线兜底、共享包 subtree/tag 起步（总契约 `:55,77`）；RelayGo 的 deploy/sync 链路保持原样，接中心 API 不需要改 CI 文件。

---

## 6. 版本锁定（git tag 三元组）

- 契约硬约束：规则同版本锁定，**git tag 三元组 = 代码版本 + 规则包版本 + schema 版本**（总契约 `:55`）。
- RelayGo 现状（git 实测）：`git tag -l` 输出为空、计数 `0`（尚未打任何 tag）；HEAD 为 `8d749b6`。
- 建议（未执行，仅文档）：以⑤仓 `cross-bot-api.openapi.yaml` 的 `version: 1.0.0`（`:9`）作为 schema 版本锚点，与代码版本、规则包版本一起组成三元组 tag；tag 命名与落地时机由版本管理方统一裁定，避免与 fork/upstream 同步链（`sync-upstream.yml:60-77`）冲突。

---

## 7. 禁止事项

1. **不得复制契约**：三件套唯一一份在第⑤仓（总契约 `:78`、`:181-185`）；RelayGo 只通过 subtree/tag 引用与中心 API 读取，不在本仓存副本（总契约 `:77`）。
2. **不得改 worker.js 业务逻辑**：现网 1350 行在运行（总契约 `:125`「现有（不改业务逻辑，仅按需接中心 API）」）；只允许改中心端点常量/字符串或追加导出、新文件，封禁/验证/转发主流程（`worker.js:417-543,1108-1350`）保持原样。
3. **不得把 `secrets.env` 提交**：`.gitignore:9-10` 已排除 `secrets.env` 与 `wrangler.local.toml`；`deploy.sh:4-9` 明确两文件分离与不入库，`README.md:91` 同样声明；真实凭据只在本地与 Actions secrets 中流转（`deploy.sh:159-167`、`README.md:121-124`）。
4. 其它铁律：不改 fork/upstream 双 remote 拓扑（总契约 `:41`）；配置模板一律占位符、不写真实值（总契约 `:86`）；只写本路独占文件 `docs/contract-usage.md`（总契约 `:209`）。
