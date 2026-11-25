> status: done
> evidence_level: A（全部结论可追到 worker.js 行号；README.md / wrangler.toml 行号）
> gaps: 见文末「gaps」节（含中心配置尚未本地化、TS 重写未落地等未完成项）
> 证据清单: worker.js（全文 1-1350 行）、README.md（1-134 行）、wrangler.toml（1-10 行）、5仓施工总契约.md（第 121-129 / 204-226 行）

# RelayGo 能力清单与边界文档（R3）

> 适用范围：第②仓 `RelayGo`（私聊转发 Bot）。本文只描述现状与边界，不改动任何现网逻辑。
> 唯一依据：`worker.js` / `README.md` / `wrangler.toml` 与 5 仓施工总契约。

---

## 1. 现有命令清单（逐条给行号）

命令通过三条入口分发：**群聊消息**、**所有者私聊菜单**、**话题内回复**，外加**回调按钮**与**注册菜单**。

### 1.1 命令注册（setMyCommands 分级菜单）

| 作用域 | 注册命令 | 行号 |
|---|---|---|
| 普通用户私聊 `all_private_chats` | `start`、`ping` | `worker.js:237-243` |
| 群管理员 `all_chat_administrators` | `ping`、`ban`、`unban` | `worker.js:246-253` |
| 所有者私聊 `chat(chat_id=ownerId)` | `menu`、`ping` | `worker.js:256-263` |

注册入口函数 `setupBotCommands` 定义于 `worker.js:234`，被自动绑定（`worker.js:461`）、手动绑定（`worker.js:509`）、刷新按钮（`worker.js:746`）、`/sync`（`worker.js:779`）、`ensureCommandsSynced`（`worker.js:766`）调用。

### 1.2 命令分支逐条定位

| 命令 | 分支位置 | 代码位置（行号） | 入口场景 |
|---|---|---|---|
| `/bind` | 群聊手动绑定 | `worker.js:478-479` | 群聊 |
| `/menu` | 所有者菜单 | `worker.js:795` | 私聊（所有者） |
| `/cancel` `/bcancel` | 取消广播 | `worker.js:801` | 私聊（所有者） |
| `/confirm` | 确认广播 | `worker.js:864` | 私聊（所有者，等待确认态） |
| `/broadcast` | 创建广播 | `worker.js:938` | 私聊（所有者） |
| `/bcontinue` | 续发广播 | `worker.js:961` | 私聊（所有者） |
| `/ban`（带 uid） | 本地封禁 | `worker.js:977` | 私聊（所有者） |
| `/unban`（带 uid） | 本地解封 | `worker.js:996` | 私聊（所有者） |
| `/welcome` | 设欢迎消息 | `worker.js:1014` | 私聊（所有者） |
| `/welbtn` | 设欢迎按钮 | `worker.js:1019` | 私聊（所有者） |
| `/reply`（无参） | 关自动回复 | `worker.js:1026` | 私聊（所有者） |
| `/reply`（带参） | 设自动回复 | `worker.js:1031` | 私聊（所有者） |
| `/sync` `/sync_commands` | 同步命令菜单 | `worker.js:778` | 私聊（所有者） |
| `/start` | 所有者启动 | `worker.js:785` | 私聊（所有者） |
| `/start` | 已验证用户重发欢迎 | `worker.js:1170` | 私聊（已验证用户） |
| `/start refresh_*` | 联合验证刷新 | `worker.js:1167`、`worker.js:1209` | 私聊（用户） |
| `/start` | 本地验证发起 | `worker.js:1264` | 私聊（新用户，验证态） |
| `/ping` | 所有者私聊 | `worker.js:790` | 私聊（所有者） |
| `/ping` | 群聊 / 话题 | `worker.js:1044` | 已绑定群 |
| `/ping` | 用户私聊 | `worker.js:1132` | 私聊（用户） |
| `/ban`（话题内） | 封禁当前话题用户 | `worker.js:1070-1077` | 话题内（所有者） |
| `/unban`（话题内） | 解封当前话题用户 | `worker.js:1078-1085` | 话题内（所有者） |

### 1.3 回调按钮（callback_data，仅所有者可触发）

分发闸门：`worker.js:422-427`（只有 `callback_query.from.id === ownerId` 才进入 `handleOwnerCallback`，其余回 `🚫`）。

| callback_data | 职责 | 行号 |
|---|---|---|
| `toggle_union` | 开/关联合封禁（写 `config:union_ban`） | `worker.js:702-708` |
| `cycle_verify_local` | 轮换本地验证模式 off→math→sticker（联合封禁开启时禁止） | `worker.js:709-720` |
| `guide_welcome` | 欢迎消息设置指引（提示用，不改 KV） | `worker.js:722-730` |
| `guide_reply` | 自动回复设置指引（提示用，不改 KV） | `worker.js:731-737` |
| `guide_broadcast` | 进入广播等待内容态 | `worker.js:738-743` |
| `refresh_menu` | 刷新面板与命令菜单 | `worker.js:745-751` |

按钮定义位置：设置面板 `generateSettingsMenu` 于 `worker.js:629-636`（`toggle_union` 631、欢迎/自动回复 632、广播/刷新 633、本地验证 636）。

---

## 2. 每个命令的职责与权限要求（谁能执行）

权限锚点统一为 `ownerId = String(env.OWNER_ID)`（`worker.js:419`）。私聊菜单入口只在该私聊来自所有者时进入（`worker.js:536-539`，`currentUserId === ownerId` 才调 `handleOwnerMenu`）；群组话题内回复仅所有者可发（`worker.js:1064-1065`）。

| 命令 | 职责 | 谁能执行（证据） |
|---|---|---|
| `/bind` | 把机器人绑定为转发目标群：核验 is_forum、自身管理员与「管理话题」权限后写 `config:group_id` | **仅机器人所有者**：非 owner 直接回绝 `worker.js:483-485`；必须群聊非私聊 `worker.js:479` |
| `/menu` | 打开管理面板（联合封禁/验证/自动回复/广播入口） | 仅所有者私聊（`worker.js:537-539` → `worker.js:795`） |
| `/cancel` `/bcancel` | 清空广播状态与草稿 | 仅所有者私聊（`worker.js:801-805`） |
| `/confirm` | 按草稿执行广播，分批发送并回报统计 | 仅所有者，且处于 `waiting_confirm` 态（`worker.js:863-877`） |
| `/broadcast` | 带文本直接建草稿，或进入等待内容态（支持媒体/相册） | 仅所有者私聊（`worker.js:938-959`） |
| `/bcontinue` | 从指定 offset 续发未完成的广播 | 仅所有者私聊（`worker.js:961-974`） |
| `/ban`（带 uid） | 把指定 uid 写入本地封禁标记 `is_banned` | 仅所有者私聊（`worker.js:977-995`） |
| `/unban`（带 uid） | 清除指定 uid 的本地封禁标记 | 仅所有者私聊（`worker.js:996-1012`） |
| `/welcome` | 写 `config:welcome_msg` | 仅所有者私聊（`worker.js:1014-1018`） |
| `/welbtn` | 解析并写 `config:welcome_buttons`（最多 3 个，URL 白名单 http/https/tg） | 仅所有者私聊（`worker.js:1019-1025`，解析器 `worker.js:331-372`） |
| `/reply` | 无参删除自动回复配置；带参写入 | 仅所有者私聊（`worker.js:1026-1036`） |
| `/sync` `/sync_commands` | 手动全量同步三级命令菜单 | 仅所有者私聊（`worker.js:778-783`） |
| `/start`（所有者） | 启动提示 + 确保菜单同步 | 仅所有者私聊（`worker.js:785-788`） |
| `/start`（用户） | 已验证用户重发欢迎消息；新用户触发验证流程 | 任意私聊用户（`worker.js:1170`、`worker.js:1264`） |
| `/start refresh_*` | 联合验证状态刷新（清 gban 缓存 + 查中心） | 任意私聊用户，且需联合封禁开启（`worker.js:1167`、`worker.js:1209` → `handleUnionRefresh` `worker.js:1237`） |
| `/ping` | 返回延迟（基于 msg.date 计算） | 所有者私聊 `worker.js:790-793` / 已绑定群内任意人 `worker.js:1044-1050` / 用户私聊 `worker.js:1132-1136` |
| `/ban`（话题内） | 封禁「当前话题所映射的用户」（thread→user 反查 `worker.js:1055-1062`） | 仅所有者，且必须在绑定群的话题消息内（`worker.js:1064-1065`、`1070-1077`） |
| `/unban`（话题内） | 解封当前话题映射用户 | 仅所有者，同上（`worker.js:1078-1085`） |
| 回调按钮 | 面板开关/指引/广播/刷新 | 仅所有者（闸门 `worker.js:422-427`；`handleOwnerCallback` 696 行起） |

> 说明：命令文本以 `.split('@')[0].trim()` 归一化（群聊 `worker.js:478`、群组 `worker.js:1043`、话题 `worker.js:1069`、用户私聊 `worker.js:1131`），故带 bot username 后缀（如 `/ping@MyBot`）同样命中。

---

## 3. 能力矩阵：本仓做哪些、不做哪些

### 3.1 本仓实现的能力（依据 README 功能特性 13-57 行 + worker.js）

| 能力 | 实现位置 | 说明 |
|---|---|---|
| 私聊 → 群组 Topic 转发 | `worker.js:548-596`（`forwardMessage`）、`worker.js:1292-1350`（`initializeUser`） | 一人一独立话题；建话题名带 UID 后缀 `worker.js:1297-1300` |
| 一人一 Topic 映射 | `user:<uid>` 写 `worker.js:1315`、`thread:<tid>` 写 `worker.js:1319` | 双向映射，内存+KV 双层 |
| 群内回复回传用户 | `worker.js:1041-1105`（`handleGroupMessage`）、转发 `worker.js:1087` | 仅所有者；thread→user 反查 `worker.js:1056-1062` |
| 回复引用 / 编辑标签 | `worker.js:90-135`（`buildMessagePrefix` / `buildReplyEntities`）、`worker.js:155-209` | 支持「回复：」引用块与「✏️ 消息已更新」；caption 1024 字截断 `worker.js:177-193` |
| 媒体组相册批量转发 | `worker.js:546`、`worker.js:560-595`（300ms 防抖 / 最长 3s，`copyMessages`） | 相册聚合后一次发 |
| Topic 失效自动恢复 | `worker.js:279-297`（`clearStaleTopicMapping`）、`worker.js:598-609`（`forwardToGroupWithRecovery`） | 话题被删后重建并保留封禁态 |
| 本地人机验证 | `worker.js:1260-1290`（`handleLocalVerification`） | 算术 `worker.js:1268-1271`、贴纸 `worker.js:1265-1267`；失败即本地封禁 `worker.js:1285-1288`；180s 超时 |
| 联合封禁（客户端消费） | `worker.js:1147-1163`、`worker.js:1237-1258` | 查中心 `/check_ban` `worker.js:1154`，gban 结果缓存 24h `worker.js:14`、`1156` |
| 联合 Turnstile 验证（客户端消费） | `worker.js:1213-1225` | 拼 deep-link 跳中心 WebApp `worker.js:1216-1218` |
| 本地封禁/解封 | `worker.js:977-1012`、`worker.js:1070-1085` | 即时写 KV，立即可见 |
| 自定义欢迎消息 + 按钮 | `worker.js:374-386`（`sendWelcomeMessage`）、`worker.js:1014-1025` | 品牌尾巴 `FIXED_BRAND_MSG` `worker.js:13` |
| 自动回复 | `worker.js:1031-1036`、`worker.js:1186-1197` | session 600s TTL（`worker.js:1198`）实现「每 10 分钟一次」 |
| 广播（分批 + 续发 + 跳封禁） | `worker.js:808-858`（`sendBroadcastBatch`）、`worker.js:863-959`、`961-974` | 每批 500，单次 25s 上限 `worker.js:825`，跳过封禁用户 `worker.js:836-839`，25 条让渡 1s `worker.js:853` |
| 分级命令菜单同步 | `worker.js:234-268`、`worker.js:758-770` | 三级作用域；一次性同步标记 `config:commands_synced` |
| 延迟探测 `/ping` | `worker.js:790`、`worker.js:1044`、`worker.js:1132` | — |
| Webhook 验签 | `worker.js:396-403` | `X-Telegram-Bot-Api-Secret-Token` 可选校验，向下兼容 |
| 健康检查 / CORS / 错误上报 | `worker.js:408`、`worker.js:391`、`worker.js:16-19`、`worker.js:320-328` | 根路径返回 running 状态 |
| Worker 内存缓存 | `worker.js:21-35` | 30 分钟 TTL，超 2000 条清空 `worker.js:33` |
| Serverless 部署 | `wrangler.toml:1-3`（name/main/compatibility_date）、README 53-57 行 | 纯 Cloudflare Workers + KV |

### 3.2 本仓不做的能力

| 不做项 | 归属（契约席次） | 契约依据 |
|---|---|---|
| 群风控 / 反广告 / 昵称检测 / 审计账本 | ① `TG-ADSkiller_bot` 群管核心 | 契约第 13 行、第 40 行 |
| 跨平台桥接（Discord / Matrix） | ③ `TG-Bridge` | 契约第 15 行 |
| 频道订阅门禁 / 频道身份处置 | ④ `TG-ChannelBot` | 契约第 16 行 |
| 联合封禁**服务端**、公共配置 API、manifest、Schema、68 表 DDL | ⑤ `TG-Center` | 契约第 17 行、第 181-185 行 |
| Mini App | 本期不做（契约明确） | 契约第 90 行 |
| VPS / 常驻 MTProto / D1 直写 | ①/⑤，非本仓 | 契约第 59-61 行 |

---

## 4. 与第①仓（群管核心）的边界

- **本仓只做私聊转发，不管群。** RelayGo 中「群」仅作为转发目标容器（`config:group_id`，写于 `worker.js:454` / `worker.js:505`），群内消息处理只覆盖两种情形：所有者 `/ping`（`worker.js:1044`）与所有者话题内回复/`/ban`/`/unban`（`worker.js:1052-1085`），其余群消息不参与（`worker.js:1053` 过滤服务消息与 bot 消息）。
- **不承载群管核心能力**：无踢人/禁言/消息风控/昵称判定/审计账本等逻辑（对比契约第 40 行列出的主仓 `flows/ services/ storage/ rules/ signals/ commands/` 全留主仓）。
- **权限模型独立**：本仓权限锚点只有 `OWNER_ID`（`worker.js:419`）一个，群管核心的多角色/审批体系不在本仓（`worker.js:483-485`、`1064-1065`）。
- **身份独立**：每 bot 用自身 `from.id` 作锚点、绑定表各自独立（契约第 64 行）；本仓的 `user:<uid>` / `thread:<tid>` 映射（`worker.js:1315/1319`）即本仓自有绑定，不复用①仓绑定表。

## 5. 与第⑤仓（共享中心）的关系

- **封禁名单从中心拉**：联合封禁开启时调用中心 `/check_ban`（`worker.js:1154`，中心地址常量 `worker.js:10`），结果缓存 `gban:<uid>` TTL=24h（`worker.js:1149-1158`、`worker.js:14`）；联合验证刷新走中心 `/check_verify_temp`（`worker.js:1244`）。
- **配置从中心取（契约目标）**：契约要求 manifest / `config.schema.json` / `cross-bot-api.openapi.yaml` 唯一一份放第⑤仓（契约第 78 行），各 bot 引用单一真源（第 80 行）。
- **现状差异（gap）**：当前 `union_ban` / `verify_mode` / `welcome_msg` / `auto_reply_msg` 等仍由本仓本地 KV 维护（如 `worker.js:613-617`、`worker.js:702-720`、`worker.js:1014-1036`），尚未改为从中心配置 API 读取；中心地址仍是上游既有服务 `verify.wzxabc.eu.org`（`worker.js:10`），非第⑤仓中心服务。
- **本仓是消费方不是生产方**：联合封禁的「双签 + 冷静期 + lazy 校验」在中心实现（契约第 91 行），本仓只发查询请求，不写中心数据。

## 6. 明确列出：本仓不实现的能力

1. **频道管理**：无频道订阅门禁 `cap.onb_08`、无频道身份处置；归第④仓（契约第 16、150-166 行）。
2. **群风控**：无指纹判定 / 消息风控 / 昵称 if 短路链（契约第 32 行所述主仓逻辑）、无反广告词库归一化、无处罚/审批账本；归第①仓（契约第 40 行）。
3. **跨平台桥接**：无 Discord webhook / Matrix /sync 适配器；归第③仓（契约第 15、131-148 行）。
4. **中心服务端本身**：不实现联合封禁服务端、公共配置 API、Schema / manifest 定义、68 表 DDL；归第⑤仓（契约第 17、168-200 行）。
5. **Mini App**：本期不做（契约第 90 行）。
6. **常驻运行时**：纯 Workers（契约第 121-129 行要求保持 `worker.js` + CI 形态），不引入 VPS / D1 直写。

## 7. 后续可扩展点（只列，不实现）

> 以下均为「本期不做、仅登记」的方向；未在 worker.js 中实现，也未改动现网逻辑。

- 把 `union_ban` / `verify_mode` 等本地 KV 配置改为拉取第⑤仓公共配置 API（对齐契约第 78-80 行）。
- 中心地址由写死常量（`worker.js:10-12`）改为可配置 env / 契约客户端（对齐契约第 178 行 contract 客户端）。
- 私聊文本 200 字硬截 + 超长转 Queues（契约第 84 行）；当前仅 caption 做 1024 截断（`worker.js:177-193`）。
- 引入第⑤仓 `shared/ts-core` 的编译期库与能力 manifest 自适应（契约第 171-180 行）。
- 广播可靠性增强（失败重试 / 死信）；当前失败仅计数（`worker.js:851-852`）。
- 补 `.trellis/` mini-trellis 骨架、`AGENTS.md` 单一真源指针、`docs/` 契约引用说明（契约第 126-128 行）。

---

## gaps（未完成项 / 未验证项）

1. **中心配置未本地化**：`union_ban`/`verify_mode` 等仍本地 KV（`worker.js:613-617`、`702-720`），未接入第⑤仓公共配置 API；中心地址仍是上游 `verify.wzxabc.eu.org`（`worker.js:10`），非第⑤仓服务。
2. **TS 重写未落地**：契约第 121-129 行要求 RelayGo 仅补指针/骨架，未要求 TS 重写；本仓现仍为单文件 `worker.js` 1350 行，本次未改其业务逻辑。
3. **`.trellis/` 与 `AGENTS.md` 指针**：契约要求补 mini-trellis 骨架与单一真源指针（第 126-128 行），本次任务范围仅 `docs/capabilities.md`，未创建/修改这些文件（超出本任务可写范围）。
4. **本次未运行语法/运行时校验**：本任务为静态梳理，未执行 `node --check worker.js` 等；命令清单结论来自源码静态阅读与 `grep -n`（已执行，见证据清单），未做运行时触发验证。
5. **权限断言来源**：权限结论基于代码静态分支（`worker.js:419/483-485/536-539/1064-1065/422-427`），未做真实 Telegram 权限实测。
