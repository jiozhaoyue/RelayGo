> status: draft / RelayGo 后端约定与 spec 索引
> evidence_level: 本仓文件实测 + 契约原文直引
> gaps: 无（本轮只补上下文，不涉及业务代码改动）
> 证据清单: worker.js:389-390（export default/fetch）；worker.js:281-667（env.KV）；worker.js:10（CENTRAL_API_URL）；RelayGo 根目录无 package.json；总契约:80/96

# RelayGo 后端 spec 索引

> Language: 中文（契约 R10-2，spec 语言改中文，见共享总契约 §三 收口 R10）。
> 本仓规则真源在共享总契约 `D:/Repo/Telegram-repo/TG-ADSkiller_bot/.trellis/research/_t3-relay-v3/5仓施工总契约.md`，本目录只记本仓特有约定，不复制规则。

## 一、本仓后端约定

- **单文件 Workers**：`worker.js`（1350 行）是 Cloudflare Workers 单文件实现，入口为 `export default { async fetch(request, env, ctx) }`（`worker.js:389-390`）。
- **零依赖**：仓库根目录无 `package.json`，现网运行不依赖 npm 包；补上下文时不得引入需构建/打包的依赖。
- **KV 存储**：数据全部走 Cloudflare KV，绑定名 `KV`（`worker.js:281` 起 `env.KV.get/put/delete`，含配置、用户数据、会话线程与封禁缓存）。
- **只读纪律**：`worker.js` 是不可改业务逻辑的现网真源；只在末尾追加导出或新建文件，不改业务逻辑。

## 二、反向依赖禁令

- **禁止反向依赖**：本仓 **不 import 第⑤仓 `TG-Center/shared/ts-core` 或任何中心库**；与中心交互 **只调中心 API**。
- 中心 API 的唯一契约 = `D:/Repo/Telegram-repo/TG-Center/contract/cross-bot-api.openapi.yaml`（现网已连的中心地址见 `worker.js:10` 的 `CENTRAL_API_URL`）。
- 本仓作为第②仓，是独立 Workers 运行时；共享 Schema / manifest 的单一真源在第⑤仓，本仓只引用不拷贝。

## 三、spec 目录

- `index.md`：本文件，后端 spec 索引与本仓特有约定。
- 其余 topic 按后续任务施工需要补充，且必须遵守上述中文语言与单一真源纪律。
