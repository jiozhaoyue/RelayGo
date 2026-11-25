> status: done（README 追加段落草案；不覆盖原 README.md）
> evidence_level: A（全部结论可追到文件:行号：总契约与 docs/ 现有六份文档 + 本轮 ls 实测）
> gaps: ① 本文件是草案，是否并入主 README.md 由主人/工作流决定，本路未改动 README.md；② 六份文档清单来自本轮 `ls -1 D:/Repo/Telegram-repo/RelayGo/docs/` 实测，其中 runbook.md 为本路新增的运维补充，若工作流后续增删文档需同步更新本清单；③ 第⑤仓 TG-Center 的契约端点落地后，contract-usage.md 需要复核刷新
> 证据清单: 5仓施工总契约.md（:9-19,23-35,39-42,76-80,101-129,204-216）；本轮实测 `ls -1 D:/Repo/Telegram-repo/RelayGo/docs/` → 5repo-position.md / capabilities.md / ci-and-sync.md / configuration.md / contract-usage.md / credential-hygiene.md / runbook.md；docs/5repo-position.md:1-30；docs/ci-and-sync.md:1-20；docs/capabilities.md:1-9；docs/configuration.md:1-4；docs/contract-usage.md:1-6；docs/credential-hygiene.md:1-4；README.md:1-7,85-124

# README 追加段落草案（README-APPENDIX.md）

> 用法：将以下「以下为追加正文」分隔线之间的内容整体追加到本仓 `README.md` 末尾。
> 本文件本身不覆盖、不替换原 README.md；原 README 的项目介绍、功能特性、部署教程均保持不变。

---

以下为追加正文 ↓↓↓

## 🧭 在 5 仓体系中的位置（第②仓）

本仓 `RelayGo` 是 5 仓施工体系的**第②仓**，职责为 **Telegram 私聊转发 Bot**（纯 Cloudflare Workers + KV，无服务器常驻）。五个仓的精确席位如下（依据《5 仓施工总契约》§一，本文所指契约均指该文件）：

| 席位 | 仓名 | 职责 |
|:---:|---|---|
| ① | `TG-ADSkiller_bot` | 群管核心 Bot（现网 Python 真源 + TS 重写基线） |
| ② | `RelayGo`（本仓） | 私聊转发 Bot（CF Workers + KV），五仓中唯一带 fork/upstream 双 remote 的既有仓 |
| ③ | `TG-Bridge` | 跨平台桥接 Bot（Discord / Matrix） |
| ④ | `TG-ChannelBot` | 纯频道管理 Bot |
| ⑤ | `TG-Center` | 共享中心：`shared/ts-core` 库 + 中心服务（联合封禁 + 公共配置 API） |

交付口径：4 个 Bot + 1 个中心服务 + 1 个共享库 = 6 个交付单元；可部署运行时 5 个；git 仓 5 个（库与服务同住第⑤仓）。本仓保持既有 `.git` 与 `origin` / `upstream` 双 remote，通过 `sync-upstream` 工作流定时同步上游（`README.md:93-107`）。

本仓与共享中心的关系：中心是可选增强，中心不可用时 RelayGo 仍能独立完成私聊转发主流程（联合封禁关闭时根本不调用中心；调用失败也不阻断转发）。当前 `worker.js` 内中心端点仍是现网写死值，接入第⑤仓契约 `/v1/...` 端点尚未落地。

## 📚 新增文档索引（docs/）

| 文档 | 内容 |
|---|---|
| [docs/5repo-position.md](docs/5repo-position.md) | 本仓在 5 仓体系中的定位、席位、依赖方向 |
| [docs/capabilities.md](docs/capabilities.md) | 现网能力清单、命令清单与边界（只读实测） |
| [docs/ci-and-sync.md](docs/ci-and-sync.md) | 三套 GitHub Actions、upstream 同步与多实例部署机制 |
| [docs/configuration.md](docs/configuration.md) | 配置项清单（仅键名，全脱敏）与改法 |
| [docs/contract-usage.md](docs/contract-usage.md) | 如何引用第⑤仓共享契约与当前差距 |
| [docs/credential-hygiene.md](docs/credential-hygiene.md) | 凭据脱敏/gitignore/轮换与验收命令 |
| [docs/runbook.md](docs/runbook.md) | 运维 Runbook：日常运维、故障处理、中心失联降级、完整部署流程与每步验收命令（本轮增补） |

## 🔗 共享总契约

全部施工以**共享总契约**为唯一依据，路径：

```
D:/Repo/Telegram-repo/TG-ADSkiller_bot/.trellis/research/_t3-relay-v3/5仓施工总契约.md
```

该契约钉死了 5 仓精确枚举、已验证技术事实、40 题拍板硬约束、每仓目录骨架与铁律。本仓所有文档均以其为准；如与本仓既有历史文档冲突，以总契约为准。

以上为追加正文 ↑↑↑
