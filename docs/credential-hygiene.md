> status: done（全脱敏，仅记录键名与结构，零真实值）
> evidence_level: A（只读实证：文件:行号 + 实际执行的验收命令输出）
> gaps: 验收命令 `git ls-files | grep -iE 'secrets|.env|.key|.pem'` 实际输出 `secrets.example`（公开占位符模板，不含真实值），严格意义上 Result≠空；详见第 5 节
> 证据清单: .gitignore:6-10；secrets.env:3,6,7,10,13,16-19（仅键名）；wrangler.toml:1-9；wrangler.local.toml 结构（键名：name/main/compatibility_date/workers_dev/routes/[[kv_namespaces]]/binding/id）；README.md:89-91,107-124；deploy.sh:6-9,57-66,82-167,169-189；.github/workflows/deploy.yml:63,66,69；deploy-bot2.yml:63,66,69；worker.js:322,385,398-400,419（env 引用）；实际执行命令输出见第 4、5 节

# RelayGo 凭据卫生核查

## 1. 当前凭据存放位置（仅位置，零值）

| 位置 | 状态 | 内容性质 | 证据 |
|---|---|---|---|
| `secrets.env` | 本地文件，gitignore | 本地凭据与个性化配置：9 个键（仅键名：`CLOUDFLARE_API_TOKEN` / `BOT_TOKEN` / `OWNER_ID` / `CUSTOM_DOMAIN` / `WEBHOOK_SECRET` / `BOT_TOKEN2` / `CUSTOM_DOMAIN2` / `WEBHOOK_SECRET2` / `KV_NAMESPACE_ID2`） | `secrets.env:3,6,7,10,13,16-19`；`deploy.sh:7,57-60` |
| `wrangler.local.toml` | 本地文件，gitignore | 由 `deploy.sh` 从公开模板自动生成并回填的真实部署配置：KV id、自定义域名路由（键名：name/main/compatibility_date/workers_dev/routes/[[kv_namespaces]]/binding/id） | `README.md:91`；`deploy.sh:6,23,82-88,98-150`；`wrangler.toml:5-9`（公开模板仅注释） |
| Worker Secrets（远端） | Cloudflare 控制台 | `BOT_TOKEN` / `OWNER_ID` / `WEBHOOK_SECRET`，由部署脚本或 CI 写入，运行时映射 `env.BOT_TOKEN` / `env.OWNER_ID` / `env.WEBHOOK_SECRET` | `deploy.sh:159-167`；`.github/workflows/deploy.yml:63,66,69`；`worker.js:322,385,398-400,419` |
| GitHub Actions secrets（远端） | 仓库级 / environment 级 | `CLOUDFLARE_API_TOKEN` / `WORKER_NAME` / `KV_NAMESPACE_ID` / `CUSTOM_DOMAIN` / `WEBHOOK_SECRET` / `TG_BOT_TOKEN` / `TG_OWNER_ID` | `README.md:107-124` |

公开模板 `secrets.example`（`secrets.example:1-21`）与 `wrangler.toml`（`wrangler.toml:1-9`）不含真实值，可入库。

## 2. 两者已在 .gitignore 的确认

`.gitignore` 相关行（原文）：

- `.gitignore:6`：`# 本地部署配置与密钥（脱敏：真实配置绝不提交）`
- `.gitignore:8`：`.wrangler/`
- `.gitignore:9`：`secrets.env`
- `.gitignore:10`：`wrangler.local.toml`

实际执行 `git check-ignore -v secrets.env wrangler.local.toml`（在 `D:/Repo/Telegram-repo/RelayGo` 下，退出码 0）：

```text
.gitignore:9:secrets.env	secrets.env
.gitignore:10:wrangler.local.toml	wrangler.local.toml
```

结论：`secrets.env` 与 `wrangler.local.toml` 均被 `.gitignore` 明确忽略，均未被 git 跟踪。

## 3. 轮换步骤（改值 → wrangler secret put → 验 → 旧值作废）

以主实例 `BOT_TOKEN` 为例（第二实例把变量名换成 `BOT_TOKEN2` 对应实例，键名见 `secrets.env:16-19`）：

1. **改值**：在本地 `secrets.env` 更新目标键的值（`secrets.env` 已 gitignore，不入 git；`README.md:91`）。
2. **写入 Worker Secret**：`printf '%s' "$BOT_TOKEN" | wrangler secret put BOT_TOKEN -c wrangler.local.toml`，与部署脚本第 161 行一致；`OWNER_ID` 对应第 162 行，`WEBHOOK_SECRET` 对应第 163-165 行。CI 路径由 `.github/workflows/deploy.yml:63,66,69`（及 `deploy-bot2.yml:63,66,69`）从 GitHub secrets 自动注入。
3. **验**：用 `wrangler secret list -c wrangler.local.toml` 确认新 secret 已存在（只列名称不回显值）；重新部署后按 `deploy.sh:192-201` 冒烟（`/start` 收欢迎消息、Topics 群管理权限、`/bind`），并用 worker 健康检查确认服务正常（`README.md:110`）。
4. **旧值作废**：到 Telegram 侧用 BotFather 重置旧 Bot Token、在 Cloudflare 控制台吊销旧 API Token、重新生成 `WEBHOOK_SECRET`；旧值在 `secrets.env` 与 GitHub secrets 中一并替换，确保旧值不再被任何端点接受。
5. **轮换范围连带**：若换 `CUSTOM_DOMAIN`，`deploy.sh:147-150` 检测到新路由会更新 `wrangler.local.toml`，并重新 `setWebhook`（`deploy.sh:172-189`）。

注意：真实值全程只在本地文件 / Wrangler 远端 / GitHub secrets 中流动，本文与配置文档均不记录任何值。

## 4. 验收命令：git check-ignore

任务书指定命令：`git check-ignore secrets.env wrangler.local.toml`。实际执行（加 `-v` 以显示命中的规则，退出码 0）：

```text
$ git check-ignore -v secrets.env wrangler.local.toml
.gitignore:9:secrets.env	secrets.env
.gitignore:10:wrangler.local.toml	wrangler.local.toml
```

结果：两项均被忽略，**通过**。

## 5. 全仓扫明文命令与例外

任务书指定命令：`git ls-files | grep -iE 'secrets|.env|.key|.pem'`（期望为空）。实际执行输出：

```text
$ cd D:/Repo/Telegram-repo/RelayGo && git ls-files | grep -iE 'secrets|.env|.key|.pem'; echo "退出码(1=无匹配)=$?"
secrets.example
退出码(1=无匹配)=0
```

结果：**严格意义上不为空**，命中 1 个文件 `secrets.example`。分析：

- 该文件是公开占位符模板（`secrets.example:1-21`），所有值位置为空（`KEY=` 形式），不含真实凭据；其存在是 `README.md:91`「本地配置与公开模板分离」设计的预期产物。
- 正则 `.env` 中的 `.` 是通配符，会连带命中 `secrets.example`；即便把正则收紧为 `\.env$`，`secrets.example` 仍会因 `secrets` 字面量命中。
- `secrets.env` 与 `wrangler.local.toml` 均未出现在输出中，说明真实凭据文件确实未入库。

结论：真实凭据入库风险为**通过**（两个真实敏感文件均未被跟踪）；任务书「输出应为空」的字面要求为**未通过**，命中项为无害的公开模板，已在 gaps 中如实登记。若后续要求字面为空，可考虑把公开模板改名为不含 `secrets`/`.env` 子串的文件名（需主代理裁定后再动，本文不改任何现有文件）。
