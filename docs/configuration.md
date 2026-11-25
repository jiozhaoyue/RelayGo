> status: done（全脱敏，仅记录键名与结构，零真实值）
> evidence_level: A（只读实证：文件:行号 + 实际执行的验收命令输出）
> gaps: 验收命令 `git ls-files | grep -iE 'secrets|.env|.key|.pem'` 实际输出 `secrets.example`（公开占位符模板，非真实凭据），严格意义上不为空；详见 docs/credential-hygiene.md
> 证据清单: 总契约 §三 R2/R8、§四②、§五（5仓施工总契约.md:44-49,82-87,121-129,204-216）；RelayGo secrets.env:3,6,7,10,13,16-19（仅键名）；secrets.example:1-21；wrangler.toml:1-9；wrangler.local.toml 结构（键名：name/main/compatibility_date/workers_dev/routes/[[kv_namespaces]]/binding/id）；README.md:89-91,107-124；deploy.sh:6-9,57-66,82-167；.github/workflows/deploy.yml:63,66,69；deploy-bot2.yml:63,66,69；worker.js:281-510（env 引用）；TG-Center/contract/config.schema.json:21-516

# RelayGo 配置文档

## 1. 配置项清单（仅键名，值一律不写）

### 1.1 `secrets.env` 本地凭据文件（gitignore，键名见 `secrets.env:3,6,7,10,13,16-19`）

| 环境变量名 | 含义 | 是否必填 | 默认值 | 证据 |
|---|---|---|---|---|
| `CLOUDFLARE_API_TOKEN` | Cloudflare API Token，部署脚本用于认证（权限含 Workers Scripts:Edit + Workers KV Storage:Edit） | 是 | 无 | `secrets.example:5-7`；`deploy.sh:89`（Cloudflare 认证段） |
| `BOT_TOKEN` | 主实例 Telegram Bot Token，Worker 运行时凭据 `env.BOT_TOKEN` | 是 | 无 | `secrets.example:9-10`；`worker.js:322-324,385`；`deploy.sh:161` |
| `OWNER_ID` | 主实例管理员 Telegram 数字 UID，Worker 运行时凭据 `env.OWNER_ID` | 是 | 无 | `secrets.example:12-13`；`worker.js:419`；`deploy.sh:162` |
| `CUSTOM_DOMAIN` | 主实例自定义域名，webhook 必须指向自有域名（workers.dev 存在 TLS 证书校验问题） | 否（强烈建议） | 空（回退 workers.dev） | `README.md:89`；`secrets.example:15-17`；`deploy.sh:64,172-179` |
| `WEBHOOK_SECRET` | 主实例 webhook 鉴权密钥，写入 Worker Secret `env.WEBHOOK_SECRET` | 否（强烈建议） | 空（不验签） | `README.md:90`；`secrets.example:19-21`；`worker.js:398-400`；`deploy.sh:163-165` |
| `BOT_TOKEN2` | 第二实例 Telegram Bot Token（多实例扩展位） | 否 | 无 | `secrets.env:16`（仅键名）；`README.md:113-119` |
| `CUSTOM_DOMAIN2` | 第二实例自定义域名 | 否 | 无 | `secrets.env:17`（仅键名）；`README.md:113-119` |
| `WEBHOOK_SECRET2` | 第二实例 webhook 鉴权密钥 | 否 | 无 | `secrets.env:18`（仅键名）；`README.md:113-119` |
| `KV_NAMESPACE_ID2` | 第二实例 KV 命名空间 ID | 否 | 无 | `secrets.env:19`（仅键名）；`README.md:113-119` |

说明：`secrets.env` 共 9 个键（命令 `grep -cE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=' secrets.env` → 9）；公开模板 `secrets.example` 只含前 5 个键（`secrets.example:7,10,13,17,21`）。

### 1.2 `wrangler.toml` 公开模板（无密钥，`wrangler.toml:1-9`）

| 配置项 | 含义 | 是否必填 | 默认值 |
|---|---|---|---|
| `name` | Worker 名称 | 是 | `relaygobot`（`wrangler.toml:1`） |
| `main` | 入口文件 | 是 | `worker.js`（`wrangler.toml:2`） |
| `compatibility_date` | Workers 兼容日期 | 是 | `2024-09-23`（`wrangler.toml:3`） |
| `[[kv_namespaces]]`（注释模板） | KV 绑定，真实 id 不写入公开模板 | 否 | 注释状态（`wrangler.toml:5-9`） |

### 1.3 `wrangler.local.toml` 本地真实部署配置（gitignore，由 `deploy.sh` 生成，结构见键名清单）

| 配置项 | 含义 | 是否必填 | 默认值 |
|---|---|---|---|
| `name` / `main` / `compatibility_date` | 由公开模板复制的基础字段 | 是 | 同 1.2（`deploy.sh:82-88`） |
| `workers_dev` | 是否启用 workers.dev 域名 | 否 | 由脚本生成 |
| `routes` | 自定义域名路由（pattern 来自 `CUSTOM_DOMAIN`） | 否 | 无（`deploy.sh:46-50,147-150`） |
| `[[kv_namespaces]].binding` | KV 绑定名，对应 `env.KV` | 是 | `KV`（`worker.js:281`；`deploy.sh:131-145`） |
| `[[kv_namespaces]].id` | 真实 KV 命名空间 ID，只回填本文件 | 是 | 无（`deploy.sh:98-145`） |

### 1.4 CI/CD 环境变量（GitHub Actions secrets，不落盘，`README.md:107-124`）

| 名称 | 含义 | 是否必填 | 默认值 | 证据 |
|---|---|---|---|---|
| `WORKER_NAME` | 部署目标 Worker 名（多实例环境级） | 按实例 | 无 | `README.md:117` |
| `KV_NAMESPACE_ID` | KV 命名空间 ID（环境级），优先级低于已有 local.toml、高于现场创建 | 按实例 | 无 | `README.md:117`；`deploy.sh:64,99` |
| `TG_BOT_TOKEN` | CI 中注入 `BOT_TOKEN` 的源变量 | 是（CI） | 无 | `.github/workflows/deploy.yml:63`；`deploy-bot2.yml:63` |
| `TG_OWNER_ID` | CI 中注入 `OWNER_ID` 的源变量 | 是（CI） | 无 | `.github/workflows/deploy.yml:66`；`deploy-bot2.yml:66` |
| `WEBHOOK_SECRET` | CI 中注入同名 Worker Secret | 否（CI） | 无 | `.github/workflows/deploy.yml:69`；`deploy-bot2.yml:69` |
| `CLOUDFLARE_API_TOKEN` | 仓库级复用，多实例共用 | 是（CI） | 无 | `README.md:117` |

## 2. 与第⑤仓 Schema 的对应关系

唯一真源：`TG-Center/contract/config.schema.json`（总契约:78 规定三份契约文件唯一存于第⑤仓）。RelayGo 的运行时凭据与该文件是「引用」关系而非「值拷贝」关系——配置只放变量名/占位符，真实值留在 `secrets.env` / Worker Secrets / GitHub Actions secrets（`config.schema.json:235-240` 明确规定 `botTokenEnv` 只放变量名或 `<PLACEHOLDER>`）。

| RelayGo 侧配置项 | Schema 对应字段 | 说明 |
|---|---|---|
| `BOT_TOKEN` / `BOT_TOKEN2` | `messaging.botTokenEnv`（`config.schema.json:237-240`） | 只写环境变量名 `BOT_TOKEN`，值不进配置 |
| `CUSTOM_DOMAIN` | `messaging.webhookBaseUrl`（`config.schema.json:242-245`） | webhook 基础地址；Workers 独占入口，VPS `transport.mode = none`（总契约:59） |
| `OWNER_ID` / 管理员通知目标 | `notify.adminGroups`（`config.schema.json:454-469`） | 通知群为数组，只放引用标识/占位符（总契约:47） |
| `WEBHOOK_SECRET` 验签策略 | 无专门字段，归入 `instances[].transport` + 凭据引用约定（`config.schema.json:319-355`） | 验签密钥本身不进 Schema |
| 部署档位（Workers 免费档起步） | `deployment.tier` / `deployment.heavyTaskStrategy` / `deployment.messageLengthGate`（`config.schema.json:131-155`） | 默认 200 字硬截、超长转异步队列（总契约:58,84） |
| 队列参数（超长转异步） | `queues.concurrency` / `batchSize` / `maxRetries` / `oversizedMessageQueue`（`config.schema.json:254-290`） | 待 RelayGo 接入中心契约后按 Schema 填值 |
| 实例声明（本仓为第②席，支持多实例） | `instances[]`（`config.schema.json:65-72,381-419`） | 每项含 transport/capabilities/ownership/manifest_version |
| 能力清单 | `manifest.path` / `manifest.schemaPath` / `manifest.version`（`config.schema.json:291-318`） | 指向第⑤仓唯一契约文件 |
| 群分片归属 | `instances[].ownership.chat_shards`（`config.schema.json:357-380`） | 静态声明，变更需 drain + 滚动重启（总契约:74） |
| 联合封禁冷静期 | `thresholds.federationCalmPeriodHours`（`config.schema.json:222-226`） | 由中心服务按配置读取（总契约:91） |
| 阈值类配置 | `thresholds.*`（`config.schema.json:170-231`） | 迁移窗口、影子运行天数等集中配置 |
| bio 命中处置（若本仓启用） | `bioHit.actionTier` / `perSignal` / `auditAllTiers`（`config.schema.json:471-515`） | 四档且低档也落审计（总契约:48） |

约束：Schema 顶层 `additionalProperties: false`（`config.schema.json:22`），`ocr.channel` 为唯一 OCR 字段、历史别名一律拒绝（`config.schema.json:101-110`）。

## 3. 本地开发配置方式

1. 复制公开模板：`cp secrets.example secrets.env`（`secrets.example:1-3`），填入必填项 `CLOUDFLARE_API_TOKEN` / `BOT_TOKEN` / `OWNER_ID`（`secrets.example:2`）。可选 `CUSTOM_DOMAIN` / `WEBHOOK_SECRET` 按 `secrets.example:15-21` 填写。
2. 运行 `bash deploy.sh`（`README.md:87`；`deploy.sh:9`）：脚本 `source secrets.env`（`deploy.sh:57-60`），生成 `wrangler.local.toml`（`deploy.sh:82-88`），所有 wrangler 调用追加 `-c wrangler.local.toml`（`deploy.sh:23`），不触碰公开模板 `wrangler.toml`（`deploy.sh:130`）。
3. 脚本写入 Worker Secrets：`BOT_TOKEN` / `OWNER_ID` / 可选 `WEBHOOK_SECRET`（`deploy.sh:159-167`），再 `setWebhook`（`deploy.sh:169-189`）。
4. 本地 wrangler 开发不得低于 10 秒前台死线的命令请转后台；本仓 Worker 现网 1350 行业务逻辑只读，不改。
5. 部署后冒烟：给机器人发 `/start`、拉入开启 Topics 的群组并授管理员、必要时群内 `/bind`（`deploy.sh:192-201`）。
