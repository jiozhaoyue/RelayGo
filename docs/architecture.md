> status: done / 依据现网只读源码与部署配置实测，全程未改动 worker.js
> evidence_level: 高（所有结论均定位到 `文件:行号`，命令输出见文末证据清单）
> gaps: 见文末「未决项」；源码中 418/560/697/773/1110 行的 `const [SECRET]` 为读取时展示层脱敏占位，真实文件内容需以原文为准，本文档不臆测其原值。
> 证据清单: `worker.js`(1350 行)、`wrangler.toml`(9 行)、`deploy.sh`(201 行)、`.github/workflows/deploy.yml`(120 行)、`.github/workflows/deploy-bot2.yml`(120 行)、`.github/workflows/sync-upstream.yml`(117 行) 全文只读；校验命令 `wc -l` / `grep -n` / `git check-ignore` / `git status --short` 输出见 §8。

# RelayGo 架构与现有结构说明

> 适用范围：第②仓（私聊转发 Bot）。本文只描述**现状**，不提出任何改动现网 business logic 的方案。
> 唯一依据：`worker.js`、`wrangler.toml`、`deploy.sh`、`.github/workflows/`。本文内所有行号均指这些文件的当前版本。

---

## 1. 整体架构

RelayGo 是一个运行在 Cloudflare Workers 上的 Telegram 私聊转发机器人。它把用户私聊消息转发到已绑定的 Telegram 论坛群（Forum/Topics）中对应的话题，并把管理员在该话题内的回复转发回用户私聊。

- **运行时形态**：单个 Cloudflare Worker，入口文件 `worker.js`（`wrangler.toml:2` `main = "worker.js"`），兼容日期 `2024-09-23`（`wrangler.toml:3`）。
- **完整应用逻辑位于一个 JS 文件**：`worker.js` 共 1350 行（证据：`wc -l worker.js` → 1350）。
- **持久化**：仅使用 Cloudflare KV，绑定名固定为 `KV`（代码中全部为 `env.KV.*`，见 §3；部署时注入绑定，见 §5）。
- **零 npm 依赖**：仓库根不存在 `package.json` / `package-lock.json` / `yarn.lock` / `pnpm-lock.yaml`（证据：`ls` 命令四个文件均报 "No such file or directory"）；源码不使用任何 `import`/第三方模块，仅 Workers 运行时全局（`fetch`、`Response`、`btoa`、`setTimeout`、`console`）。CI 仅通过 `npx --yes wrangler@4` 临时拉取部署工具（`.github/workflows/deploy.yml:57`），这不是应用依赖。
- **对外入口**：Worker 的 `fetch` 处理器（`worker.js:389-414`），只接受 `POST /webhook`（`worker.js:396`）作为 Telegram Webhook 入口；其余路径返回运行状态 JSON（`worker.js:408`）。
- **外部服务依赖**： Telegram Bot API（`tgRequest`，`worker.js:218-231`，请求 `https://api.telegram.org/bot…`，`worker.js:219`）；可选的"中心化验证服务" API（`callCentralApi`，`worker.js:300-318`，基础地址常量 `CENTRAL_API_URL`，`worker.js:10`）。

---

## 2. worker.js 内部结构（逐区行号）

### 2.1 顶部常量与配置区（1-35 行）

- 项目注释头：`worker.js:1-7`。
- 中心化服务常量：`worker.js:9-14`（`CENTRAL_API_URL` 10、`CENTRAL_BOT_USERNAME` 11、`CENTRAL_WEBAPP_NAME` 12、`FIXED_BRAND_MSG` 13、`CACHE_TTL_BAN_CHECK` 14）。
- CORS 头：`worker.js:16-19`。
- Worker 级内存缓存：`worker.js:21-35`（`memCache` 22、`MEMORY_CACHE_TTL` 23＝1800000 ms/30 分钟、`memGet` 25-30、`memSet` 31-34 带 2000 条上限清理、`memDelete` 35）。

### 2.2 工具函数区（37-216 行）

- HTML 转义 `escapeHtml`：`worker.js:38-41`。
- UTF-16 长度计算 `utf16Length`：`worker.js:43-49`（用于 Telegram 1024 字 caption 限制，`worker.js:177`）。
- 消息文本抽取 `getMessageTextContent`：`worker.js:51-66`。
- 服务消息判定 `isServiceMessage`：`worker.js:68-77`。
- 回复/编辑格式化：`shouldFormatAsReply` 80-88、`buildMessagePrefix` 90-116、`buildReplyPrefix` 118-120、`shiftEntities` 122-125、`buildReplyEntities` 127-135、`isTextOnlyMessage` 137-141、`sendReplyHeader` 143-153。
- 带引用前缀转发：`forwardMessageWithPrefix` 155-209、`forwardMessageWithReply` 211-213。
- HTTP 响应助手：`jsonResponse` 215、`errorResponse` 216。
- 注意：`forwardMessageWithReply`（211-213）为已定义函数，在本读取范围内未见调用点。

### 2.3 Telegram API 与辅助区（218-386 行）

- `tgRequest`：`worker.js:218-231`（统一 Telegram API 调用、失败日志）。
- `setupBotCommands`：`worker.js:234-268`（设置三级命令菜单：普通私聊 237-243、群管理员 246-253、所有者私聊 256-264）。
- 话题失效恢复辅助：`isTopicNotFoundError` 270-277、`clearStaleTopicMapping` 279-297。
- 中心 API 调用 `callCentralApi`：`worker.js:300-318`。
- 错误上报 `reportError`：`worker.js:321-328`（向 `OWNER_ID` 发错误消息）。
- 按钮解析 `parseButtons`：`worker.js:331-372`。
- 欢迎消息 `sendWelcomeMessage`：`worker.js:375-386`。

### 2.4 入口路由区（389-414 行）

- `export default { async fetch(request, env, ctx) }`：`worker.js:389-414`。
- 路由逻辑：OPTIONS 预检 391；Webhook 路径判定 396；Secret Token 校验 398-403（仅当 `env.WEBHOOK_SECRET` 存在时启用，向下兼容）；解析 update 并 `ctx.waitUntil(handleUpdate(...))` 404-406；根路径状态响应 408；异常捕获上报 409-412。

### 2.5 核心分发区（417-543 行）

- `handleUpdate`：`worker.js:417-543`。这是全部分支的分发中心：
  - 回调查询（callback_query）：421-428（仅 owner 可进入 `handleOwnerCallback`，422-424；非 owner 返回 "🚫"，425-427）。
  - 自动绑定（my_chat_member）：430-475（管理员+非私聊+话题权限检查 436-453；写绑定 KV 454-462；成功提示 464-468）。
  - 手动绑定 `/bind`：477-521（owner 校验 483-485；论坛/管理员/管理话题权限校验 488-503；写绑定 KV 505-510）。
  - 读取 `config:group_id` 并分流：523；群消息 → `handleGroupMessage` 529-532；owner 私聊 → `handleOwnerMenu` 535-540；普通用户私聊 → `handleUserPrivateMessage` 541。

### 2.6 转发核心区（545-609 行）

- `mediaGroupBuffers`：`worker.js:546`（内存相册缓冲 Map）。
- `forwardMessage`：`worker.js:548-596`（带回复/编辑前缀走 550-552；单条无回复 `copyMessage` 554-558；相册 300ms 防抖/最长 3s 缓冲 560-595，批量 `copyMessages` 591-594）。
- `forwardToGroupWithRecovery`：`worker.js:598-609`（话题不存在时清映射并重建会话 606-608）。

### 2.7 所有者命令 handler 区（611-1038 行）

- 设置面板生成 `generateSettingsMenu`：`worker.js:612-638`。
- 屏蔽错误判定 `isUserBlockedError`：`worker.js:640-648`。
- 广播缓冲 `broadcastMediaGroupBuffers`：`worker.js:650`。
- 广播状态 KV 读写：`setBroadcastState` 652-661、`getBroadcastState` 663-671、`setBroadcastDraft` 673-683、`getBroadcastDraft` 685-694。
- 回调处理 `handleOwnerCallback`：`worker.js:696-756`（联合封禁开关 702-708、本地验证模式切换 709-720、向导提示 721-743、刷新菜单 745-751）。
- 菜单同步 `ensureCommandsSynced`：`worker.js:759-770`。
- `handleOwnerMenu`：`worker.js:772-1038`，命令清单：
  - `/sync`、`/sync_commands` 778-783；`/start` 785-788；`/ping` 790-793；`/menu` 795-799；`/cancel`、`/bcancel` 801-805。
  - 分批广播 `sendBroadcastBatch` 808-858（分页 `KV.list` 810-818、每批 500、单批最长 25s 825、封禁跳过 835-840、每 25 条暂停 1s 853）。
  - `/confirm` 广播确认 863-885；`waiting_content` 状态收集（含相册缓冲 887-923）；`/broadcast` 938-959；`/bcontinue` 961-974。
  - `/ban` 977-995；`/unban` 996-1012；`/welcome` 1014-1018；`/welbtn` 1019-1025；`/reply`（关闭）1026-1030、`/reply {内容}` 1031-1036。
  - 兜底提示 1037。

### 2.8 群消息 handler 区（1040-1105 行）

- `handleGroupMessage`：`worker.js:1041-1105`。
- 群内 `/ping` 1042-1051；仅话题消息且非服务/BOT 消息 1052-1053；`thread:{id}` → UID 反查（内存→KV）1055-1062；**仅 owner 可在话题内回复/下令** 1064-1065；话题内 `/ban` 1070-1077、`/unban` 1078-1085；转发回用户 1087；用户拉黑/注销等失败回执 1088-1104。

### 2.9 私聊主流程与验证区（1107-1350 行）

- `handleUserPrivateMessage`：`worker.js:1108-1235`。
  - 读 `user:{uid}`（内存→KV）1112-1118；本地封禁拦截 1120-1127；`/ping` 1129-1137。
  - 读联合封禁开关 1139-1145；联合封禁检查三级缓存（内存→KV→中心 API，TTL `CACHE_TTL_BAN_CHECK`）1147-1163。
  - 已验证用户分支 1165-1201：验证刷新提示 1167-1169、`/start` 欢迎 1170、`session:{uid}` 读写（TTL 600s）1172-1198、自动回复 1186-1196、转发并恢复 1200。
  - 话题映射丢失重建 1203-1206；`/start refresh_` 联合验证刷新 1208-1211。
  - 新用户：联合验证 WebApp 链接 1213-1225；本地验证模式（off/math/sticker）1226-1234。
- `handleUnionRefresh`：`worker.js:1237-1258`（清 gban 缓存 1238-1241、中心 API `/check_verify_temp` 1243-1246、通过则初始化 1248-1250）。
- `handleLocalVerification`：`worker.js:1260-1290`（sticker 1265-1267、math 1268-1272，TTL 180s；校验与失败封禁 1275-1289）。
- `initializeUser`：`worker.js:1292-1350`（未绑定群组提示 1294；`createForumTopic` 1297-1306；写双向映射 `user:{uid}`/`thread:{threadId}` 1308-1320；新用户卡片 1322-1341；欢迎消息 1342；首条消息转发 1344-1346；异常兜底 1347-1349）。

---

## 3. KV 存储设计

绑定名 `KV`（全部引用形如 `env.KV.get/put/delete/list`，行号见下列）。共 8 类 key 前缀：

| 前缀 | 存什么 | 关键行号 | TTL 策略 |
|---|---|---|---|
| `config:group_id` | 已绑定群组 ID（字符串） | 写 454、505；读 523 | 无 TTL，长期保留 |
| `config:bot_username` | Bot username 缓存 | 写 458、506；读 617、1214 | 无 TTL |
| `config:commands_synced` | 命令菜单同步标记 `'1'` | 写 462、510、747、767、780；读 762 | 无 TTL；另有一层内存缓存（759-770） |
| `config:union_ban` | 联合封禁开关 `'1'/'0'` | 读 613、703、710、1142；写 706、718 | 无 TTL |
| `config:verify_mode` | 本地验证模式 `off/math/sticker` | 读 615、716、1229；写 718 | 无 TTL |
| `config:welcome_msg` / `config:welcome_buttons` | 欢迎文本 / 欢迎按钮 JSON | 读 376、381、723-724；写 1016、1023 | 无 TTL |
| `config:auto_reply_msg` | 自动回复文本 | 读 616、732、1189；写/删 1027、1033 | 无 TTL；1187-1191 有内存缓存 |
| `user:{uid}` | 用户 JSON：`{thread_id, is_banned, user_info}` | 读 281、836、981、1000、1071/1079、1116；写 286、984/986、1003、1073/1081、1286、1315 | 无 TTL；封禁状态随用户长期保留 |
| `thread:{threadId}` | 话题 ID → 用户 ID 反查（字符串） | 读 1059；写 1319；删 292 | 无 TTL；话题失效时成对清理（279-297） |
| `gban:{uid}` | 联合封禁状态 `"true"/"false"` | 读 1152；写 1156；删 1239 | `expirationTtl: CACHE_TTL_BAN_CHECK`＝86400s/24h（1156，常量 14 行）；另内存缓存 30 分钟 |
| `session:{uid}` | 用户会话状态（时间戳 `t`、已回复 `r`、已回执编辑 `e`） | 读 1173；写 1198 | `expirationTtl: 600`（10 分钟，1198） |
| `verify_pending:{uid}` | 本地验证待处理状态（类型/答案） | 读 1262；写 1266、1270；删 1279 | `expirationTtl: 180`（3 分钟，1266、1270） |
| `broadcast_state:{id}` | 广播流程状态 `waiting_content/waiting_confirm` | 经 652-671 读写 | `expirationTtl: 3600`（1 小时，656） |
| `broadcast_draft:{id}` | 广播草稿（文本或待转发 message_ids） | 经 673-694 读写 | `expirationTtl: 86400`（24 小时，678） |

TTL 全部 6 处实测：`worker.js:656`(3600)、`:678`(86400)、`:1156`(CACHE_TTL_BAN_CHECK=86400)、`:1198`(600)、`:1266`(180)、`:1270`(180)（证据：`grep -n expirationTtl worker.js`）。
`KV.list` 仅一处：广播分页枚举 `user:` 前缀（`:814`，`listOpts = { prefix: 'user:' }` 812-818）。
KV 均配一层 Worker 内存缓存（`memGet/memSet/memDelete`，25-35 行；`MEMORY_CACHE_TTL` 1800s），KV 写入处通常伴随 `memDelete`（如 707、719、988、1005、1240）。

---

## 4. 消息流转

### 4.1 私聊消息 → 判断 owner → 转发 → 回执

1. Telegram 将 update POST 到 `/webhook`；可选校验 `X-Telegram-Bot-Api-Secret-Token`（`worker.js:396-406`），随后 `ctx.waitUntil(handleUpdate(...))` 异步处理并立即回 `{ok:true}`。
2. `handleUpdate`（417-543）读取 `ownerId = String(env.OWNER_ID)`（419），按 update 类型分发：callback_query 421-428、my_chat_member 430-475、`/bind` 477-521。
3. 取 `config:group_id`（523）；若消息来自已绑定群且是话题消息 → `handleGroupMessage`（529-532）；否则若为私聊：
   - `msg.from.id === ownerId` → owner 菜单处理（535-540，`handleOwnerMenu`）。
   - 其他用户 → `handleUserPrivateMessage`（541）。
4. 普通用户私聊（`handleUserPrivateMessage` 1108-1235）：本地封禁检查（1120-1127）→ 联合封禁检查（1139-1163）→ 分支：
   - 已有 `user:{uid}.thread_id`：更新 `session:{uid}`（1172-1198），编辑消息首回执"✅ 更新后的消息已转达"（1180-1184），自动回复只发一次（1186-1196），最后 `forwardToGroupWithRecovery`（1200）→ `forwardMessage`（548-596）→ 依情况 `copyMessage`/`copyMessages`/`sendMessage` 到目标群（555-594）。
   - 新用户：联合验证发 WebApp 按钮（1213-1225）或本地 math/sticker 验证（1226-1234、1260-1290），通过后 `initializeUser`（1250、1283）。
5. `initializeUser`（1292-1350）：`createForumTopic` 建话题（1300）→ 写 `user:{uid}` 与 `thread:{tid}` 双向映射（1315、1319）→ 群内发"新用户接入"卡片（1333-1341）→ 给用户发欢迎消息（1342）→ 转发触发消息（1344-1346）。
6. 群内回复回传：owner 在话题内发言 → `handleGroupMessage`（1041-1105）由 `thread:{tid}` 反查 uid（1055-1062）→ owner 校验（1065）→ `forwardMessage(..., userId, ...)` 转发回私聊（1087）→ 用户拉黑/注销等失败时在话题内发错误回执（1088-1104）。
7. 话题被删的恢复链：Telegram 报错 → `isTopicNotFoundError`（270-277）→ `forwardToGroupWithRecovery`（598-609）→ `clearStaleTopicMapping`（279-297）→ `initializeUser(..., {recreate:true, preserveBan:...})`（608）。

### 4.2 绑定流程（群 ↔ Bot）

- 自动：Bot 被设为管理员且群开启话题时（`my_chat_member`，431-475），校验 `can_manage_topics`（437-443）、`is_forum`（446-453），写 `config:group_id`（454）。
- 手动：owner 在群内发 `/bind`（477-521），校验论坛/管理员/话题权限（488-503），写同一 key（505）。

---

## 5. 部署拓扑

### 5.1 组件

- **Worker**：`relaygobot`（公开模板 `wrangler.toml:1`），入口 `worker.js`（`:2`），兼容日期 `2024-09-23`（`:3`）。真实 Worker 名由 CI secrets 注入（`.github/workflows/deploy.yml:22`、`:38`），公开模板不含真实名。
- **KV 命名空间**：绑定 `KV`。模板中 KV 段被注释（`wrangler.toml:5-9`），真实 id 在部署时注入：CI 从 `secrets.KV_NAMESPACE_ID`（`deploy.yml:23`、`:48-50`）写入生成的 `wrangler.ci.toml`；本地 `deploy.sh` 从 `secrets.env` 的 `KV_NAMESPACE_ID`（`deploy.sh:64`、:105-108）或现有 `wrangler.local.toml`（`deploy.sh:101-104`）取 id，没有则 `wrangler kv namespace create KV` 创建（`deploy.sh:110-127`），回填只写 `wrangler.local.toml`（`deploy.sh:130-145`）。
- **Secrets**：`BOT_TOKEN` / `OWNER_ID` 必写（`deploy.sh:161-162`；`deploy.yml:63-66`），`WEBHOOK_SECRET` 可选（`deploy.sh:163-166`；`deploy.yml:68-70`）。代码中读取 `env.BOT_TOKEN`、`env.OWNER_ID`、`env.WEBHOOK_SECRET`（`worker.js:322-324`、398-400、419、697、773、1049、1065、1087 等）。
- **可选自定义域名**：`secrets.env` 的 `CUSTOM_DOMAIN`（`deploy.sh:64`）→ `deploy.sh` 生成 `routes = [{ pattern = "${CUSTOM_DOMAIN}", custom_domain = true }]`（`:46-52`）；CI 同样注入（`deploy.yml:41-46`）。设置原因：Telegram 对 `*.workers.dev` 存在 TLS 验签问题，webhook 优先指向自有域名（`deploy.sh:169-180`；`deploy.yml:72-80`）。
- **Webhook**：`setWebhook` 指向 `https://<domain>/webhook`（`deploy.sh:172-190`；`deploy.yml:82-88`）。

### 5.2 部署路径（两条，共用同一 `worker.js`）

1. 本地一键：`bash deploy.sh`（201 行）。流程：读 `secrets.env`（57-61）→ 校验 token/owner（63-78）→ 从模板生成 `wrangler.local.toml`（83-87、40-54）→ Cloudflare 认证（89-96）→ KV 准备（98-145）→ `wrangler deploy`（152-157）→ 写 secrets（159-167）→ setWebhook（169-190）→ 校验（192-195）。
2. CI：`deploy.yml`（main 实例，120 行）与 `deploy-bot2.yml`（第二实例 @zhaoyue_chatbot，独立 Worker/KV/域名，`deploy-bot2.yml:1-4`、`:20`），均 push main 触发（`:6-9`），现场生成 `wrangler.ci.toml`（`:32-53`），`wrangler@4 deploy`（`:55-57`），写 secrets（`:59-70`），setWebhook（`:72-88`），smoke test 校验根路径 `"status":"running"`（`:90-98`），失败回滚（`:100-106`）与 Telegram 通知（`:108-120`）。
3. 上游同步：`sync-upstream.yml`（117 行）每 6 小时从 `abcxyz-123456/RelayGo` 拉取（`sync-upstream.yml:9-12`、`:34`），可快进/合并/冲突开 PR（`:56-99`），同步成功后显式 dispatch 两个 deploy 工作流（`:101-107`）。这解释了为何本 fork 的 Worker 代码与上游同源。

### 5.3 配置脱敏边界（只读事实）

- 公开 `wrangler.toml`（9 行）只有 name/main/compatibility_date + 注释掉的 KV 段，**无真实凭据**（`wrangler.toml:1-9`）。
- `secrets.env` 与 `wrangler.local.toml` 均被 `.gitignore` 排除（证据：`git check-ignore secrets.env wrangler.local.toml` 两行均输出文件名），`git status --short` 未把它们列为待提交文件。

---

## 6. 与共享中心的关系

- 源码内置**可选**的中心化验证服务接入：常量 `CENTRAL_API_URL = "https://verify.wzxabc.eu.org"`（`worker.js:10`）、`CENTRAL_BOT_USERNAME = "RelayVerifyBot"`（`:11`）、`CENTRAL_WEBAPP_NAME = "verify"`（`:12`）；调用封装 `callCentralApi`（`:300-318`）。
- 中心 API 被用到的端点：`/check_ban`（`worker.js:1154`，联合封禁查询）与 `/check_verify_temp`（`:1244`，验证状态刷新）。WebApp 验证链接由 `:1216-1224` 拼装（base64url payload：`uid`、`bot`、`ts`）。
- 开启条件完全由 owner 在设置面板控制 `config:union_ban`（开关：`:702-708`；读取：`:613`、`:1140-1145`）。**默认关闭**（无 KV 值时 `unionBanValue !== '1'/'true'`，`:613-614`）。
- 关闭联合封禁后，走本地验证模式 `off/math/sticker`（`:1227-1233`、`:1260-1290`），`off` 时直接 `initializeUser`（`:1232`）——**不调用中心 API，独立可运行**。`callCentralApi` 失败返回 `null`（`:309-317`），主流程有降级分支（`:1246`），不会崩溃；网络失败被记录日志但不影响纯本地转发主路径。
- 结论：共享中心是**可选增强**，`worker.js` 的转发主链路（私聊 → KV 话题映射 → 群话题）不依赖中心服务；不接入也能独立完成转发。这与总契约 §二/§六给出的"可选接入"方向一致（依据：任务书所附 `5仓施工总契约.md:57-60` 运行时约束）。

---

## 7. 不可改动区域（稳定区 / 改前必三思）

以下区域属于现网在跑的核心，任何改动前必须完整回归消息流转（§4）：

1. **`handleUpdate` 分发骨架**（`worker.js:417-543`）：所有 update 类型的分流中枢；私聊/群聊/owner/callback 判定一旦改错会全局串线。
2. **`initializeUser` 双向映射写入**（`worker.js:1292-1350`，尤其 `:1315`、`:1319`）：`user:{uid}` ↔ `thread:{tid}` 是全系统索引；改键名或结构会使群内回复和话题恢复全部失效。
3. **`forwardMessage` / `forwardMessageWithPrefix` 转发实现**（`:155-209`、`:548-596`）：包含 1024 字 caption 截断（`:177-193`）、entities 偏移（`:122-135`）、媒体组 300ms/3s 防抖（`:560-595`）；改动极易造成消息丢失或 Telegram API 400。
4. **话题失效恢复链**（`:270-297`、`:598-609`）：删除话题后自动重建，牵涉 KV 与内存双清（`:291-295`），顺序错会残留脏映射。
5. **owner 鉴权检查**（`:423`、`:483-485`、`:1065`）：多处"仅 owner 可操作"硬校验，去掉会造成越权。
6. **secret token 校验**（`:398-403`）：Webhook 防伪入口，降级需显式确认。
7. **KV key 命名与 TTL**（§3 全表，尤其 `:656`、`:678`、`:1156`、`:1198`、`:1266`、`:1270`）：旧数据按这些前缀存储，改前缀会丢失现网用户话题映射；TTL 调错会提前清掉封禁/会话状态。
8. **广播分批逻辑**（`:808-858`、`:863-974`）：25s/批、500/批、每 25 条 sleep 1s 的节流是 Workers 时限与 Telegram 限流的经验值，改动前需压测。
9. **部署脱敏边界**：`wrangler.toml`（`:1-9`）保持干净模板，真实 KV id/域名只进 gitignored 的 `wrangler.local.toml`（`deploy.sh:130-145`）或 CI secrets（`deploy.yml:22-28`）；任何改动不得把凭据写回公开模板。
10. **上游同步机制**（`sync-upstream.yml:56-107`）：本 fork 与上游同源，直接改 `worker.js` 会被 6 小时一次的同步覆盖；如需改造应走上游 PR 或调整同步策略（需主人裁定）。

> 注：源码读取过程中在 `worker.js:418`、`:560`、`:697`、`:773`、`:1110` 呈现 `const [SECRET]` 展示层脱敏占位行，其下文使用 `token`/`groupKey` 等变量（例：`:419` 用 `env.OWNER_ID`、`:561` 用 `groupKey`）。这是读取工具的脱敏表现，真实文件 grep 无该字面串，本文档不做还原猜测；上述分区行号依据 Read 全文输出给出，函数边界与调用关系可由 `grep -nE '^(async )?function'` 复核。

---

## 8. 校验记录与未决项

### 8.1 本次实际执行的校验命令与输出

| 命令（在 `D:/Repo/Telegram-repo/RelayGo` 执行） | 关键输出 |
|---|---|
| `wc -l worker.js wrangler.toml deploy.sh .github/workflows/*.yml` | `1350 worker.js` / `9 wrangler.toml` / `201 deploy.sh` / `120 deploy-bot2.yml` / `120 deploy.yml` / `117 sync-upstream.yml` |
| `ls package.json package-lock.json yarn.lock pnpm-lock.yaml` | 四个文件均 `No such file or directory` → 零 npm 依赖成立 |
| `git status --short` | 仅 `?? .trellis/`、`?? AGENTS.md.tmp`、`?? 改进与架构互通建议.md`；无 secrets.env / wrangler.local.toml |
| `git check-ignore secrets.env wrangler.local.toml` | 两文件均输出自身文件名 → 已忽略，未纳入 git |
| `grep -oE '(config\|user\|thread\|gban\|session\|broadcast_state\|broadcast_draft\|verify_pending):' worker.js \| sort \| uniq -c` | config 49、user 20、thread 5、gban 3、broadcast_draft 2、broadcast_state 2、session 1、verify_pending 1 |
| `grep -nE '^(async )?function \|^export default\|^const …' worker.js` | 给出 §2 全部函数定义行号 |
| `grep -nE 'env\.[A-Z_]+' worker.js`、`grep -nE 'env\.KV\.(get\|put\|delete\|list)' worker.js`、`grep -n expirationTtl worker.js` | 给出 §3 全部 KV 读写与 6 处 TTL 行号 |
| `grep -n 'const \[SECRET\]' worker.js` | 无输出（脱敏占位仅存在于读取展示，不在真实文件） |

### 8.2 未决项 / gaps

- `worker.js` 的 5 处脱敏展示行（418、560、697、773、1110）原值未还原；涉及令牌/缓冲键的局部语句不在本文逐字描述范围内，仅按可见上下文说明其用途。如需逐字引用请主人提供可读原文的授权路径。
- `wrangler.local.toml` 与 `secrets.env` 含真实凭据且已 gitignore，按铁律未读取，故本地实际 KV id、域名、Worker 名不在本文记录；只描述其生成/注入机制。
- 未执行任何运行时验证（未部署、未发真实 Telegram 请求）；本文为静态源码分析，所有"能运行"的结论限于代码路径完整性。
- `worker.js:211-213` 的 `forwardMessageWithReply` 未见调用点，是否遗留死代码需主人确认，本文不做删除建议。
- 契约里"可选接入共享中心"的第⑤仓（TG-Center）具体 API 契约尚未在本仓出现；本文仅描述本仓现有的 `verify.wzxabc.eu.org` 中心端点，未假设未来 TG-Center 的接口形态。
