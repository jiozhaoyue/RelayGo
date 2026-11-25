> status: done（运维 Runbook 交付；不改 worker.js 任何业务逻辑）
> evidence_level: A（全部结论可追到文件:行号；所有"验收命令"均给出完整可执行形式；本轮未在线上环境实测，命令形式来自本仓现网脚本与 CI 已用命令）
> gaps: ① 未在线上 Cloudflare 账号实际执行 wrangler tail / rollback（本轮只读取证，无凭据、无线上权限）；② `wrangler kv key put` 的精确参数形式本轮未执行，执行前请先跑 `npx --yes wrangler@4 kv key put --help` 核对；③ 第⑤仓 TG-Center 中心 API 地址目前仍是 worker.js 内写死值，runbook 中的中心开关按现网行为描述，待中心仓契约落地后需复核端点；④ 多实例（bot2）的域名/Webhook 互不冲突依赖各实例独立 CUSTOM_DOMAIN，本轮未实测线上并发写 setWebhook 的冲突行为
> 证据清单: 总契约（`D:/Repo/Telegram-repo/TG-ADSkiller_bot/.trellis/research/_t3-relay-v3/5仓施工总契约.md:14,41,121-129,204-216`）；DEPLOY.md（:41-45,47-58,59-88,90-113,117-122）；deploy.sh（:4-9,19-24,56-72,74-96,98-145,152-167,169-190,192-201）；wrangler.toml（:1-9）；secrets.example（:1-21）；.gitignore（:6-10）；worker.js（:9-14,21-30,281-296,299-318,321-325,376-390,396-400,454-462,505-510,523,613,624,631,656-681,703-733,814-853,981-1003,1055-1081,1112-1163）；.github/workflows/deploy.yml（:55-57,59-69,78-98,100-103）；README.md（:85-91,93-124）；CHANGELOG.md（:12-20,43-46）；docs/configuration.md（:1-4,24,80-82）；docs/credential-hygiene.md（:28-35,37-45,49-75）

# RelayGo 运维 Runbook（R7）

> 适用范围：第②仓 `RelayGo`（Telegram 私聊转发 Bot，Cloudflare Workers + KV）。
> 唯一依据：`5仓施工总契约`、本仓 `worker.js` / `deploy.sh` / `DEPLOY.md` / `.github/workflows/`。
> 本 Runbook 只描述运维动作，不改动现网业务逻辑；所有真实凭据一律以 `<占位符>` 表示，禁止把真实值写进本文件或任何入库文件。

---

## 0. 前置约定（命令里的占位符怎么读）

| 占位符 | 含义 | 来源 |
|---|---|---|
| `<RELAYGO_DIR>` | 本仓根目录，本机为 `D:/Repo/Telegram-repo/RelayGo` | 任务书给定 |
| `<BOT_TOKEN>` | Telegram 机器人 token | `secrets.env` 的 `BOT_TOKEN`（`secrets.example:9-10`），**禁止回显** |
| `<OWNER_ID>` | 机器人所有者的纯数字 UID | `secrets.example:12-13` |
| `<CUSTOM_DOMAIN>` | 已托管在 Cloudflare 的自有域名 | `secrets.example:15-17` |
| `<WEBHOOK_SECRET>` | webhook 验签密钥，仅 `A-Za-z0-9_-` | `secrets.example:19-21`、`deploy.sh:70-72` |

所有 wrangler 命令一律追加 `-c wrangler.local.toml`（真实部署配置），绝不触碰公开模板 `wrangler.toml`（`deploy.sh:19-24`、`DEPLOY.md:107-113`）。本机没有 `wrangler.local.toml` 时，先按第 4 节完整部署流程生成，不要手写进去。

---

## 1. 日常运维

### 1.1 查日志（wrangler tail）

```bash
# 进入仓库根目录
cd <RELAYGO_DIR>

# 持续 tail（长驻命令，按需按 Ctrl+C 结束；日志含 worker.js 的 console.error 上报）
npx --yes wrangler@4 tail relaygobot -c wrangler.local.toml
```

- Worker 名取自 `wrangler.toml:1` 的 `name = "relaygobot"`；本地真实配置由 `wrangler.local.toml` 覆盖。
- 重点看三类错误：`Central API Error [...]` / `Central API Network Error [...]`（`worker.js:310,315`，中心侧）、`[TopicRecovery] ...`（`worker.js:296`，话题映射自愈）、`🚨 Error: ...`（`worker.js:321-325`，`reportError` 主动推给 OWNER 的告警）。
- 若只需短时采样、不希望前台长驻，可用：
```bash
cd <RELAYGO_DIR> && timeout 10 npx --yes wrangler@4 tail relaygobot -c wrangler.local.toml
```
  （单条命令 ≤10 秒；本 Runbook 中的运维命令若需长时间观察，请在独立终端里运行。）

**验收命令（日志链路是否活着）**：
```bash
cd <RELAYGO_DIR> && npx --yes wrangler@4 whoami -c wrangler.local.toml
```
参照 `deploy.sh:89-96`：输出含 `logged in` / `You are logged in` / `Account` 即认证链路正常（`deploy.sh:91-95` 的判定口径）。

### 1.2 改配置

配置项分三类，改法不同（完整键名清单见 `docs/configuration.md`）：

1. **Secret（`BOT_TOKEN` / `OWNER_ID` / `WEBHOOK_SECRET`）**：用 wrangler secret put，stdin 喂入，绝不回显（`deploy.sh:159-167`）：
```bash
cd <RELAYGO_DIR>
printf '%s' "$BOT_TOKEN"      | npx --yes wrangler@4 secret put BOT_TOKEN      -c wrangler.local.toml
printf '%s' "$OWNER_ID"       | npx --yes wrangler@4 secret put OWNER_ID       -c wrangler.local.toml
printf '%s' "$WEBHOOK_SECRET" | npx --yes wrangler@4 secret put WEBHOOK_SECRET -c wrangler.local.toml
```
2. **业务配置（`config:welcome_msg` / `config:union_ban` / `config:verify_mode` / `config:auto_reply_msg` / `config:group_id` 等，均在 KV）**：优先在群里用现网命令改（`/welcome` `/welbtn` `/reply` `/menu`，见 `worker.js:613-631,723-733,1016-1033`；`/bind` 绑定群组见 `DEPLOY.md:82-86`）。确需命令行改 KV 时：
```bash
# 注意：此形式本轮未在线上执行，先核参数再改；--binding 名称固定为 KV（deploy.sh:141）
cd <RELAYGO_DIR> && npx --yes wrangler@4 kv key put --help
cd <RELAYGO_DIR> && npx --yes wrangler@4 kv key put "config:union_ban" "0" --binding KV -c wrangler.local.toml
```
3. **部署配置（`wrangler.local.toml` 中的 KV id / 域名路由）**：不要手改；删除 `wrangler.local.toml` 后重跑 `bash deploy.sh` 让脚本从模板重建（`DEPLOY.md:110-113`、`deploy.sh:83-87`）。

**验收命令（改完确认）**：
```bash
cd <RELAYGO_DIR> && npx --yes wrangler@4 secret list -c wrangler.local.toml
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getMe"
```
第一条只列 secret 名称不回显值（`docs/credential-hygiene.md:42-43`）；第二条输出含 `"ok":true`（`deploy.sh:74-78` 的校验口径）。业务配置改完在群里发 `/menu`，核对回显的状态行（`worker.js:624-631`）。

### 1.3 回滚

CI 已内建失败自动回滚：部署成功但 setWebhook 或冒烟失败时，`npx --yes wrangler@4 rollback -c wrangler.ci.toml`（`.github/workflows/deploy.yml:100-103`），并通过 Telegram 通知管理员（`deploy.yml:103-104`）。人工回滚：

```bash
# 1) 回到上一个已部署的 Worker 版本（CI 同款命令，本地配置）
cd <RELAYGO_DIR> && npx --yes wrangler@4 rollback -c wrangler.local.toml

# 2) 若需要连代码一起回退，优先用安全的 revert，不改写历史
cd <RELAYGO_DIR> && git log --oneline -5
cd <RELAYGO_DIR> && git revert <要撤销的提交SHA>

# 3) 确认 webhook 未被误改
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getWebhookInfo"
```

**验收命令（回滚后服务是否恢复）**：
```bash
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getMe"
cd <RELAYGO_DIR> && curl -s --max-time 20 "https://<CUSTOM_DOMAIN>/"
```
根路径健康检查与 CI 冒烟口径一致（`.github/workflows/deploy.yml:90-98`，CI 里 `BODY=$(curl -s --max-time 30 "${BASE}/")`）。

---

## 2. 故障处理

### 2.1 KV 不可用

**症状**：`wrangler tail` 出现 KV 读写异常；用户私聊无响应或反复要求重新验证；群内 `/menu` 状态读不出来。KV 是 RelayGo 唯一持久层——用户话题映射 `user:<uid>` / `thread:<threadId>`（`worker.js:281-296,1112-1116`）、`config:*`（`worker.js:376,454,523,613`）、联合封禁缓存 `gban:<uid>`（`worker.js:1149-1156`）、会话 `session:<uid>`（`worker.js:1172-1198`）全在 KV。

**排查**：
```bash
cd <RELAYGO_DIR> && npx --yes wrangler@4 kv namespace list -c wrangler.local.toml
cd <RELAYGO_DIR> && grep -n -A3 '^\[\[kv_namespaces\]\]' wrangler.local.toml
```
`deploy.sh:101-104` 用同样的 namespace list 逻辑找 KV id；`[[kv_namespaces]]` 的 `binding` 必须等于 `KV`（`deploy.sh:140-143`、`DEPLOY.md:41-45`）。

**恢复**：
```bash
# 绑定缺失或 id 不对：删掉本地真实配置，让 deploy.sh 重新创建/回填 KV 并重新部署
cd <RELAYGO_DIR> && rm -f wrangler.local.toml
cd <RELAYGO_DIR> && bash deploy.sh
```

**验收命令**：
```bash
cd <RELAYGO_DIR> && grep -q '^binding = "KV"' wrangler.local.toml && echo "KV 绑定配置存在"
cd <RELAYGO_DIR> && npx --yes wrangler@4 whoami -c wrangler.local.toml
# 在 Telegram 给机器人发 /start，应收到欢迎消息（deploy.sh:198-201）
```

### 2.2 Webhook 失效

**症状**：用户私聊机器人完全无响应；`wrangler tail` 看不到 `/webhook` 请求（`worker.js:396` 的路径判定）。

**排查**：
```bash
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getWebhookInfo"
```
看返回里的 `url` 是否等于 `https://<CUSTOM_DOMAIN>/webhook`（`deploy.sh:172-174`）。**关键坑**：Telegram 对 `*.workers.dev` 存在 TLS 证书验证失败（`certificate verify failed`），webhook 必须用自有域名（`DEPLOY.md:67,92-97`、`README.md:89`）；日志出现该报错先查域名而不是查代码。若配了验签，还要确认 `secret_token` 与 Worker 的 `WEBHOOK_SECRET` 一致（`worker.js:398-400` 校验请求头 `X-Telegram-Bot-Api-Secret-Token`，`deploy.sh:182-184` 设置）。

**恢复**（与 `deploy.sh:169-190` 同款，重新 setWebhook）：
```bash
# 不带验签
curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/setWebhook?url=https://<CUSTOM_DOMAIN>/webhook&drop_pending_updates=false"
# 带验签（与 deploy.sh:184 一致）
curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/setWebhook?url=https://<CUSTOM_DOMAIN>/webhook&secret_token=<WEBHOOK_SECRET>&drop_pending_updates=false"
```

**验收命令**：
```bash
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getWebhookInfo"
```
输出 `"ok":true` 且 `url` 命中自有域名即恢复（`deploy.sh:192-195` 的校验）。

### 2.3 转发送达失败

**症状**：用户私聊消息收不到群话题、群里回复用户失败，或提示话题不存在。现网行为：话题被删后会识别 `message thread not found` 并自愈清理失效 KV 映射，下次发信自动重建（`CHANGELOG.md:43-46`、`worker.js:281-296`）；用户拉黑/注销会识别 `isUserBlockedError` 并给友好提示（`CHANGELOG.md:45-46`）。

**排查**：
- 群里先确认机器人是管理员且有「管理话题」权限（`DEPLOY.md:82-85`）；缺权限时转发必然失败。
- 查 KV 里 `config:group_id` 是否指向正确群组（`worker.js:454,505,523`）。
- 查 `user:<uid>` 的 `thread_id` 是否失效（`worker.js:1071-1081`）；`[TopicRecovery]` 日志确认是否正在自愈（`worker.js:296`）。

**恢复**：
```bash
# 1) 群里重新绑定：发送 /bind（DEPLOY.md:85-86）
# 2) 清掉失效话题映射后让用户重发，触发自动重建（worker.js:281-296 的自愈路径）
cd <RELAYGO_DIR> && npx --yes wrangler@4 kv key get "thread:<失效的threadId>" --binding KV -c wrangler.local.toml
cd <RELAYGO_DIR> && npx --yes wrangler@4 kv key delete "thread:<失效的threadId>" --binding KV -c wrangler.local.toml
```
（`kv key get/delete` 参数同样请先以 `--help` 核对，本轮未在线上执行。）

**验收命令**：
```bash
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getMe"
```
再让用户发一条消息，群内对应话题应出现；`/ping` 应立即回 Pong（`README.md:18`、`worker.js:1135`）。

---

## 3. 与共享中心失联时的降级（中心不可用，RelayGo 仍能独立跑）

**现网事实**：中心地址写死在 `worker.js:10`（`CENTRAL_API_URL`），调用走 `callCentralApi`（`worker.js:299-318`），仅用于联合封禁的 `/check_ban`（`worker.js:1154`）。**关键降级语义**：

1. 中心返回非 2xx 或网络抛错时，`callCentralApi` 打日志并返回 `null`（`worker.js:309-317`），**不抛异常、不阻断转发主流程**。
2. `worker.js:1155` 把 `null` 解释成 `banned:false`，并写入 `gban:<uid>` 缓存 24 小时（`CACHE_TTL_BAN_CHECK = 3600*24`，`worker.js:14`、`worker.js:1156`）——**中心挂掉不会误封用户**，但注意 24 小时内不会重新问中心。
3. 未开启联合封禁时（`config:union_ban` 不等于 1/true，`worker.js:1140-1148`），**整段中心调用根本不执行**，RelayGo 完全独立。

**降级步骤（中心不可用时）**：
```bash
# 1) 确认中心侧错误确实在日志里（区分是中心挂了还是本地配置问题）
cd <RELAYGO_DIR> && timeout 10 npx --yes wrangler@4 tail relaygobot -c wrangler.local.toml

# 2) 立即关闭联合封禁，切断对中心的依赖（KV 写 "0"，worker.js:1142-1143 会读成 false）
cd <RELAYGO_DIR> && npx --yes wrangler@4 kv key put "config:union_ban" "0" --binding KV -c wrangler.local.toml

# 3) 群内 /menu 核对：联合封禁显示应为关闭（worker.js:624,631）
# 4) 若之前缓存过 gban:true 条目，按用户清理，避免已封缓存继续拦截（worker.js:1160-1162）
cd <RELAYGO_DIR> && npx --yes wrangler@4 kv key delete "gban:<对应用户UID>" --binding KV -c wrangler.local.toml
```

**验收命令（降级后主流程仍通）**：
```bash
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getMe"
```
再让用户私聊发一条消息，群话题应收到转发——这证明私聊转发主链路不依赖中心。恢复中心后再把 `config:union_ban` 写回 `"1"` 并按需清 `gban:*` 缓存，让检查重新生效。

---

## 4. 完整部署流程（先验 secrets → wrangler deploy → 验结束）

本仓推荐本地一键脚本 `deploy.sh`（`DEPLOY.md:20-31,96`、`deploy.sh:1-10`）；CI 路径由 `.github/workflows/deploy.yml` 在 push main 时自动执行同样步骤（`README.md:104-111`）。手工逐步执行时严格按下列顺序，可对照 `deploy.sh` 的 8 个阶段（`deploy.sh:56-201`）。

### 步骤 1：先验 secrets（部署前门禁）

```bash
cd <RELAYGO_DIR>
cp secrets.example secrets.env
# 用编辑器在 secrets.env 里填 CLOUDFLARE_API_TOKEN / BOT_TOKEN / OWNER_ID（必填）
# 可选：CUSTOM_DOMAIN（强烈建议，规避 workers.dev 的 TLS 验签问题）、WEBHOOK_SECRET
bash -n deploy.sh && echo "脚本语法 OK"
```
`secrets.env` 与 `wrangler.local.toml` 已在 `.gitignore:9-10` 排除（`DEPLOY.md:113`）。确认没有把它们加进 git：

```bash
cd <RELAYGO_DIR> && git check-ignore -v secrets.env wrangler.local.toml
cd <RELAYGO_DIR> && git ls-files | grep -iE 'secrets|.env|.key|.pem'
```

**验收命令**：第二条期望输出可能只有公开模板 `secrets.example`（非真实凭据，见 `docs/credential-hygiene.md:3,63-75`），绝不能有 `secrets.env` / `wrangler.local.toml`。

### 步骤 2：一键部署（内含 wrangler deploy）

```bash
cd <RELAYGO_DIR> && bash deploy.sh
```
脚本顺序：`source secrets.env`（`deploy.sh:57-61`）→ 校验 BOT_TOKEN（getMe，`deploy.sh:74-78`）→ 生成 `wrangler.local.toml`（`deploy.sh:82-87`）→ Cloudflare whoami（`deploy.sh:89-96`）→ 查找/创建 KV 并回填（`deploy.sh:98-145`）→ **wrangler deploy**（`deploy.sh:152-157`）→ 写 secrets（`deploy.sh:159-167`）→ setWebhook（`deploy.sh:169-190`）→ 校验（`deploy.sh:192-195`）。CI 等价命令为 `npx --yes wrangler@4 deploy -c wrangler.ci.toml`（`.github/workflows/deploy.yml:55-57`）。

若须手动单独跑 deploy：
```bash
cd <RELAYGO_DIR> && npx --yes wrangler@4 deploy -c wrangler.local.toml
```

### 步骤 3：验结束（三段验收）

```bash
# a) Webhook 指向正确（deploy.sh:192-195）
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getWebhookInfo"

# b) Bot 存活
cd <RELAYGO_DIR> && curl -s --ssl-no-revoke --max-time 20 "https://api.telegram.org/bot${BOT_TOKEN}/getMe"

# c) Worker 根路径健康检查（CI 冒烟同款，deploy.yml:90-98）
cd <RELAYGO_DIR> && curl -s --max-time 20 "https://<CUSTOM_DOMAIN>/"
```

**人工终验（`deploy.sh:197-201`）**：
1. 给机器人发 `/start`，应收到欢迎消息（`DEPLOY.md:80`、`worker.js:1170`）；
2. 把机器人拉进开启话题（Topics）的群组并设为管理员，需「管理话题」权限（`DEPLOY.md:82-84`）；
3. 未自动绑定时在群里发 `/bind`（`DEPLOY.md:85-86`、`worker.js:454-462`）；
4. 发 `/ping`，应立即回 Pong（`README.md:18`、`worker.js:1135`）。

任何一步失败：先看第 1 节 tail 日志，再按第 2 节对应故障处理；若刚部署完就失败，直接按第 1.3 节回滚（CI 也会自动回滚，见 `deploy.yml:100-103`）。

---

## 5. 多实例与 CI 注意事项

- 每个实例 = 独立 Worker + 独立 KV + 独立自定义域名 + 独立 Bot Token（`README.md:113-119`）；新增实例走 GitHub Environment + 复制 `deploy-bot2.yml`（`README.md:115-119`）。
- 三套 workflow：`sync-upstream.yml`（每 6 小时同步上游）、`deploy.yml`、`deploy-bot2.yml`（`docs/ci-and-sync.md:10-20`）。上游冲突会自动转 PR，不会直推（`README.md:97-102`）。
- 第三方 PR 不注入 secrets：workflow 只监听 push/schedule（`README.md:121-124`）。
- 轮换凭据后只改 Secret、不碰 `worker.js`；完整轮换步骤见 `docs/credential-hygiene.md:37-45`。
