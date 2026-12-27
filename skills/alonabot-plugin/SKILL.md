---
name: alonabot-plugin
description: 全自动创建、修改、热开发调试、端到端联调、排障或发布 AlonaBot 组件，覆盖 plugin、agent 与 webui 三类角色（包括命令、消息、工具、Agent 编排、WebUI 控制台、扩展页、HTTP、RPC、任务、配置和存储）。对接聊天平台用 alonabot-adapter。
compatibility: AlonaBot 0.7.0；Go 1.27.1+（WebUI 另按 package.json 选择 Node 工具链）。
metadata:
  alonabot-version: "0.7.0"
  updated: "2026-12-27"
---

# 开发 AlonaBot 组件（Plugin / Agent / WebUI）

> AlonaBot 0.7.0 · 最后更新 2026-12-27

用户只需说明“想做什么”或“修什么”，由 AI 自动推进全流程：识别目录与组件角色 → **主动查核锁定 SDK 的原生高阶特性** → 建工程或接入现有仓库 → 编码与单测 → **默认热开发模式调试** → **询问一次是否做真实联调** → 打包验证与受控交付。仅在需求有歧义、开启真实联调前（只问一次）和对外不可逆操作（push、PR、推送 `v*` 标签、商店提交）时向用户确认。完整编排与能力探测细则见[全自动化开发、热调试与真实联调](references/autopilot-e2e.md)。

对接聊天平台时转用 `alonabot-adapter`；代码职责划分、分包、注释、测试取舍与 Git/PR 规范配合 `alonabot-engineering`。

## 1. 识别角色与主动发现原生特性

1. **入口与角色路由**：已有仓库先读 `plugin.yaml`、`go.mod` / `package.json`、仓库约定、当前 diff 与相关测试，只按本次需求增量修改。新项目按目标选择 `role`：
   - 常规功能、命令、工具、Webhook、定时任务或插件扩展页 → `role: plugin`（继续本页）；
   - 自研或替换 AI 编排引擎与模型服务 → `role: agent`，先读[开发 Agent 组件](references/agent.md)；
   - 自研或修改管理控制台 → `role: webui`，先读[开发 WebUI 组件](references/webui.md)。
2. **先查原生高阶特性，再写设计**：不要凭记忆只写平铺的最小实现。设计配置 Schema、清单或交互前，用 `SDK_DIR=$(go list -m -f '{{.Dir}}' github.com/AlonaBot/AlonaBot)` 与 `go doc` 速查当前锁定 SDK 的真实契约（例如 `contracts/configschema/declaration.go` 中的 `condition`、`options_from`、`template_list`、`slider`、`editor_mode`、`profile`、`reload`，以及 `sdk/render`、`sdk/button`、`sdk/continuation`、`sdk/ai/decide`、`sdk/tool` 等），能明显改善体验就积极选用。雷达表见[全自动化开发、热调试与真实联调](references/autopilot-e2e.md)。

## 2. 建立或接入工程

1. **新工程脚手架**：
   - Go 插件优先使用 [官方插件模板](https://github.com/AlonaBot/alonabot-plugin-template)（保留隐藏文件、排除模板 `.git`；已授权建远程仓可用 Use this template），或在 Go module 外运行 `alonabot init <dir>`。见[工程结构](https://alonabot.github.io/docs/tutorial/project)。
   - Agent 与 WebUI 可运行 `alonabot init <dir> --role agent` / `alonabot init <dir> --role webui`，或参照官方 `alonabot-agent` / `alonabot-webui` 仓库结构。
2. **身份与版本对齐**：修改 `go.mod`、`cmd/`（如有）与 `plugin.yaml` 的 `id`、`name`、`author`、`description`、`version`、`source`（商店 ID 用 `alonabot-plugin-` / `alonabot-agent-` / `alonabot-webui-` 前缀，发布时 `source` 对应实际 `github.com/owner/repo`）。新工程默认最新稳定版（本文核对到 `v0.7.0`）；旧工程保留 `go list -m -json github.com/AlonaBot/AlonaBot` 锁定的版本，以目标 SDK 源码与本地编译为准。
3. **Git 探测**：已有仓库保留历史并从最新目标分支建 `feat/主题` 或 `fix/主题`；新独立工程按需 `git init -b main` 并核对 `.gitignore`。

```fish
go get github.com/AlonaBot/AlonaBot@v0.7.0
go mod tidy
env GOTOOLCHAIN=(go env GOVERSION) go install github.com/AlonaBot/AlonaBot/cmd/alonabot@v0.7.0
```

## 3. 实现与默认热开发调试

- **Go 组件（`plugin` / `agent`）**：入口 `package plugin` 导出 `New() *sdk.Plugin`，每次 `New` 创建独立状态并在构造期注册，禁止加载时发消息或拉取订阅；保留模板 `component.FromFS(projectFiles)` 与 `//go:embed`。默认使用 `alonabot run . --data-dir <dir> --log-level debug`（`--reload=true` 自动热重载源码、清单、Schema、`i18n/`、`pages.dir` 与配置）。复用用户现有 Core 数据目录时注意 `core.lock` 交接规则，详见[全自动化开发、热调试与真实联调](references/autopilot-e2e.md)。
- **WebUI 组件（`webui`）**：SPA 前端默认保持 Core 运行并用 DevServer（如 Vite）代理 `/api`、`/plugins`、`/plugin-pages`（改写 `Origin`）做 HMR；纯静态 WebUI 直接 `alonabot run <dir> --data-dir <dir>`。详见[开发 WebUI 组件](references/webui.md)。
- **按需查阅参考**：
  - 从零开发与用户隔离示例：[待办与只读工具示例](references/examples.md)
  - 命令、事件、权限、多轮、任务、RPC、HTTP、工具与 Agent 调用：[场景与 SDK 用法](references/sdk-api.md)
  - Schema 配置、条件字段、热更新、KV、SQLite 与数据目录：[配置与存储](references/config-and-storage.md)
  - 定时订阅、外部请求与去重：[RSS 示例](references/polling.md)

## 4. 验证、真实联调与交付

1. **本地验真**：日常改动按影响选择检查，完整交付时 Go 项目执行 `gofmt`、`go vet ./...`、`go test ./...`（并发加 `-race`）、`alonabot check .`、`alonabot test .`、`alonabot build .`；WebUI 先执行 `typecheck` / `lint` / `test` 与生产构建再 `alonabot check .`。结合 `--console` 或 `POST /api/v1/debug/events` 跑通 Core 级闭环。
2. **真实联调（只问一次，自动探测，不反复打扰）**：询问用户一次是否做真实联调。不做则跳过；同意则按[全自动化开发、热调试与真实联调](references/autopilot-e2e.md)静默探测可用工具——WebUI/扩展页用浏览器自动化登录、测交互、查 Console/Network 无错并截图；聊天平台按「测试号/协议 API → 网页版 IM → 找不到网页直接用桌面客户端 Computer Use 截屏验真 → 无工具时单次提示」执行。
3. **打包、排障与发布**：排障、归档安装演练（`alonabot pack` + `alonabot plugin install`）、Release 标签发布与商店上架见[排障、发布与升级](references/release.md)。交付时如实区分单元测试、离线激活、调试注入与真实联调的实际结果，同步更新 Changelog 与 README。
