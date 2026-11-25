# RelayGo CI 与 upstream 同步机制说明

> status: done / 全部结论均有「文件:行号」或本机实测命令输出支撑
> evidence_level: 直接读取 + 本机实测（git remote -v）
> gaps: 未实测 GitHub Actions 线上运行历史（无网络侧 API 取证）；第 6 节建议步骤仅列出、未实现；CI secrets 仅见引用名，实际配置值不可见
> 证据清单: `.github/workflows/sync-upstream.yml:1-118`、`.github/workflows/deploy.yml:1-121`、`.github/workflows/deploy-bot2.yml:1-121`、`deploy.sh:1-202`、`git -C D:/Repo/Telegram-repo/RelayGo remote -v` 实测输出、`D:/Repo/Telegram-repo/TG-ADSkiller_bot/.trellis/research/_t3-relay-v3/5仓施工总契约.md:121-129,204-216`

---

## 1. 现有 workflow 清单

`.github/workflows/` 下共 3 个文件（实测目录列表：`deploy-bot2.yml` / `deploy.yml` / `sync-upstream.yml`）：

| 文件名 | 作用 | 触发条件 | 证据 |
|---|---|---|---|
| `deploy.yml` | 部署主实例 Worker 到 Cloudflare Workers，写 secrets、设 webhook、冒烟验证、失败回滚 | `push` 到 `main` 分支 + 手动 `workflow_dispatch` | `.github/workflows/deploy.yml:1`、`deploy.yml:6-9` |
| `deploy-bot2.yml` | 部署第二实例 bot2（与 bot1 同代码，secrets 取自 GitHub environment `bot2`，独立 Worker/KV/域名） | `push` 到 `main` 分支 + 手动 `workflow_dispatch` | `.github/workflows/deploy-bot2.yml:1-8`、`deploy-bot2.yml:20` |
| `sync-upstream.yml` | 定时把上游 `main` 同步进本 fork；能合并则直推，冲突则转 PR；同步成功后显式触发两个部署工作流 | 定时 `cron: "17 */6 * * *"`（每 6 小时）+ 手动 `workflow_dispatch`（可选 `mode: auto/pr`） | `.github/workflows/sync-upstream.yml:1-19` |

补充：仓库根另有本地一键部署脚本 `deploy.sh`（非 workflow），用于本机从 `wrangler.toml` 模板生成 gitignored 的 `wrangler.local.toml`、创建/复用 KV、部署、写 secrets、设 webhook 并校验（`deploy.sh:4-9`、`deploy.sh:39-54`、`deploy.sh:82-87`、`deploy.sh:98-145`、`deploy.sh:152-195`）。

---

## 2. sync-upstream.yml 详解

### 2.1 同步方向：upstream → origin

- 上游地址在 env 里固定写死为 `https://github.com/abcxyz-123456/RelayGo.git`（`sync-upstream.yml:34`）。
- 作业内 `git remote add upstream "$UPSTREAM_REPO"` 并 `git fetch upstream main`，即把上游 main 拉进来（`sync-upstream.yml:46-47`）。
- 待同步量用 `git rev-list --count HEAD..upstream/main` 计算并写入 `COUNT`（`sync-upstream.yml:51-54`）。
- 同步落点全部是**本 fork 的 origin**：快进场景 `git push origin main`（`sync-upstream.yml:61`）、合并提交场景 `git push origin main`（`sync-upstream.yml:72`）、冲突/PR 模式把上游 main 推为 origin 上的 `sync/upstream-*` 分支（`sync-upstream.yml:70,77,93`）。
- 文件头注释亦明确「从上游 abcxyz-123456/RelayGo 同步到本 fork 的 main」（`sync-upstream.yml:3`）。

结论：方向为 **upstream/abcxyz-123456 → origin/jiozhaoyue 的 main**，无反向推送逻辑。

### 2.2 冲突处理策略：转 PR，不自动强推

- 头注释钉死三档策略：可快进→直推 main；有分叉但可自动合并→产生 merge commit 推 main；**有冲突→把上游 main 推为 `sync/*` 分支并开 PR，等人工处理**（`sync-upstream.yml:3-6`）。
- 快进优先：`git merge --ff-only upstream/main`，成功则推 main 并记 `RESULT=fast-forward`（`sync-upstream.yml:56-62`）。
- 快进失败（分叉）才进入合并步骤（触发条件 `steps.ff.outcome == 'failure'`，`sync-upstream.yml:66`）：`git merge upstream/main --no-edit -m ...` 成功则推 main 并记 `RESULT=merge-commit`（`sync-upstream.yml:71-73`）。
- 合并失败即冲突：`git merge --abort` 后把上游 main 直接推为 `sync/upstream-<时间戳>` 分支，并用 `gh pr create --base main --head "$BRANCH"` 开 PR，标题标注「存在合并冲突」、正文提示人工解决后合并（`sync-upstream.yml:74-83`）。
- 手动 `mode=pr` 时跳过直推，只推分支开 PR（`sync-upstream.yml:86-99`，条件见 `:88`）。
- 由于 `GITHUB_TOKEN` 的 push 不会触发其它工作流，只有 `fast-forward` / `merge-commit` 两种直推结果才会显式 `gh workflow run deploy.yml --ref main` 与 `gh workflow run deploy-bot2.yml --ref main`（若未配置 bot2 则告警跳过）完成自动部署；PR 结果不触发部署，等人工合并后由 push 事件触发（`sync-upstream.yml:7-8,101-107`）。
- 另有 Telegram 通知与 Summary 汇总同步结果（`sync-upstream.yml:109-117`）。

结论：**有冲突一定转 PR，不自动覆盖 main**。

### 2.3 定时频率

- `on.schedule` 只有一条：`cron: "17 */6 * * *"`，注释写明「每 6 小时」（`sync-upstream.yml:10-11`），即在每小时 17 分、每 6 小时执行一次。
- `concurrency.group: sync-upstream`、`cancel-in-progress: false`，保证同步任务串行不互相取消（`sync-upstream.yml:26-28`）。

---

## 3. deploy workflow 详解

### 3.1 什么时候自动部署

- 两个部署工作流都监听 `push` 到 `main` 分支并支持手动 `workflow_dispatch`（`deploy.yml:6-9`、`deploy-bot2.yml:5-8`）；文件头注释明确「推送到 main（含 Sync upstream 工作流带来的上游更新）即自动部署」（`deploy.yml:3`）。
- GITHUB_TOKEN 直推 main 不触发其它工作流，所以同步工作流在快进/合并提交成功后会显式 `gh workflow run` 触发两个部署（`sync-upstream.yml:101-107`）。
- 并发组分别为 `production-deploy` / `production-deploy-bot2`，均为 `cancel-in-progress: false`，部署不互相打断（`deploy.yml:14-16`、`deploy-bot2.yml:13-15`）。

### 3.2 怎么验（部署流程与验证手段）

以 `deploy.yml` 为例（`deploy-bot2.yml` 步骤同构，仅 environment 与通知文案不同）：

1. `wrangler.toml` 是脱敏模板，CI 用 secrets 现场生成 `wrangler.ci.toml`（worker 名 / KV id / 域名 / 各 token 均取自 secrets），并对 KV id 做脱敏回显（`deploy.yml:3-5,21-53`）。
2. `npx --yes wrangler@4 deploy -c wrangler.ci.toml` 部署到 Workers（`deploy.yml:55-57`）。
3. 写回 `BOT_TOKEN` / `OWNER_ID` / `WEBHOOK_SECRET` 三个 Worker secrets（`deploy.yml:59-70`）。
4. 解析 webhook URL（需 `CUSTOM_DOMAIN`，否则告警跳过并说明 workers.dev 与 Telegram 的 TLS 验签问题）（`deploy.yml:72-80`）。
5. 调 Telegram `setWebhook` 指向 worker，响应必须含 `"ok":true`，否则报错退出（`deploy.yml:82-88`）。
6. **冒烟验证**：等待 5 秒后请求根路径，响应必须含 `"status":"running"`，否则判失败（`deploy.yml:90-98`）。
7. **回滚**：若部署本身成功但 webhook 或冒烟失败，自动 `wrangler rollback` 并通知 owner（`deploy.yml:100-106`）；若部署阶段就失败则单独通知、线上保持上一版本（`deploy.yml:108-113`）。
8. 全部成功则通知 owner 部署上线且冒烟通过（`deploy.yml:115-120`）。

bot2 侧对应证据：`deploy-bot2.yml:55-57`（部署）、`:59-70`（secrets）、`:72-88`（webhook）、`:90-98`（冒烟）、`:100-106`（回滚）、`:108-120`（通知）。

本地路径补充：`deploy.sh` 走 `wrangler.local.toml`，部署后用 `getWebhookInfo` 校验 url 是否落到位（`deploy.sh:192-195`）。

---

## 4. 本仓 fork 关系（实测）

执行命令：`git -C D:/Repo/Telegram-repo/RelayGo remote -v`

实测输出（原样记录）：

```
origin	https://github.com/jiozhaoyue/RelayGo.git (fetch)
origin	https://github.com/jiozhaoyue/RelayGo.git (push)
upstream	https://github.com/abcxyz-123456/RelayGo.git (fetch)
upstream	https://github.com/abcxyz-123456/RelayGo.git (push)
```

结论：`origin = jiozhaoyue/RelayGo`（本 fork，读写双向），`upstream = abcxyz-123456/RelayGo`（上游，只读来源）。这与总契约「RelayGo = ②仓，保持既有 `.git` 与 fork/upstream 双 remote」「fork 自 `abcxyz-123456/RelayGo`」一致（总契约 `:14,41`），也与 `sync-upstream.yml:34` 的 UPSTREAM_REPO 一致。

---

## 5. 5 仓体系下本仓的 CI 定位

- 总契约规定 RelayGo 为 5 仓体系第②仓，职责「私聊转发 Bot（纯 CF Workers + KV）」，交付要求是「已有 `worker.js`（1350 行）+ CI，需补：AGENTS.md 指针、.trellis 骨架、docs 契约引用说明」（总契约 `:14,121-129`）。
- 因此本仓 CI 的定位是：**保留并沿用现有 3 个 workflow 与 deploy.sh，不改现有 CI 逻辑**（worker.js 业务代码同样不动）；5 仓体系只要求「补契约引用说明」，即在不触碰部署/同步主路径的前提下，增加与第⑤仓单一真源契约的一致性校验环节（总契约 `:121-129`、`sync-upstream.yml:1-118`、`deploy.yml:1-121`、`deploy-bot2.yml:1-121`）。
- 契约单一真源位于第⑤仓（总契约 `:77-80`），本仓只需引用、不需复制契约本体；新增步骤应在现有 workflow 中作为独立校验 job/step 追加，不改动 `sync-upstream.yml:56-107` 的同步与触发链、也不改动 `deploy.yml:55-120` 的部署与回滚链。

---

## 6. 建议新增的 CI 步骤（仅列出，未实现）

以下为建议项，须在第⑤仓契约落盘后由主代理裁定实施；本节不提供实现代码、不修改任何现有 workflow：

1. **契约版本校验**：在 push/PR 触发的校验 job 中，核对本仓引用的契约版本与第⑤仓单一真源（`contract/` 下的契约文件）是否一致；版本不一致即 fail，避免 5 仓之间契约漂移（依据总契约 `:77-80` 单一真源要求；现有工作流清单 `deploy.yml:6-9` / `sync-upstream.yml:9-19` 无此校验）。
2. **凭据扫描**：在 CI 中扫描待提交内容，确保真实令牌（ Bot Token、Owner ID、KV id、域名、WEBHOOK_SECRET 等）不入库，仅允许占位符；现有机制已把部署配置与凭据分离（`deploy.yml:3-5,32-53`、`deploy.sh:4-9,19-24`），但缺自动扫描步骤，建议补上作为防线（依据总契约 `:208` 凭据脱敏要求）。
