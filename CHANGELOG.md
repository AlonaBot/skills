# 更新记录

从 0.1.0 起按技能的发行版本分组，未发布的改动写在 `Unreleased`。更早的记录按当时适用的 AlonaBot 版本分组。条目说明技能带给读者的变化，PR 编号链接用括号放在句末标点前。

## [Unreleased]

- 按改动范围选择本地检查，补充 PR 检查判读、五平台验包、官方发布审批和模板派生仓自动发布流程。

## [0.2.0] - 2026-12-26

- 为 `alonabot-plugin`、`alonabot-adapter` 与 `alonabot-engineering` 补充全自动化组件开发、默认热开发调试与能力探测真实联调流程，并完整覆盖 `plugin`、`adapter`、`agent`、`webui` 四类角色（支持从零新建与已有工程迭代排障）。
- 在 `alonabot-plugin` 中新增 `references/autopilot-e2e.md`、`references/agent.md` 与 `references/webui.md`，明确复用现有 Core/数据目录时的 `core.lock` 衔接、SPA Vite HMR 与纯静态双路径热开发，以及「只问一次是否真实联调、找不到网页版 IM 时直连桌面客户端」的四级能力探测梯队。
- 新增「原生高阶特性主动发现（Feature Discovery First）」机制与雷达表，引导 AI 在设计前速查锁定 SDK 源码（如 `contracts/configschema/declaration.go` 的 `condition`、`options_from`、`template_list`、`slider`、`editor_mode` 及 `sdk/render`、`sdk/button` 等），并同步扩充 `evals/README.md` 验收场景。
- 技能适用版本更新为 AlonaBot `v0.7.0`。插件和 Adapter 须用新 SDK 重新构建。
- 权限统一用 `.Permission(...)` 声明。补充 RPC 与工具的调用方条件、HTTP 的请求条件，工具省略条件时无法启动。
- 扩展页面改在 `plugin.yaml` 的 `pages` 声明。扫码登录改为普通页面，凭据由 Adapter 自己保存。
- Adapter 示例改用 `adapter.Context` 与 `Emit`，补充 `adapter/format`、`command/menu` 和断线上报的用法。
- 发送、任务、模型和主动对话示例改用新的函数与包名，安装命令改为 `alonabot plugin install`。

## [0.1.0] - 2026-12-22

- 推送版本标签时自动发布，每个技能提供一个可直接安装或上传的 zip。
- 新增 `alonabot-engineering`，按 Google Go Style 讲解设计取舍、注释、测试、分支、PR 和版本维护。
- `alonabot-engineering` 说明组件之间和组件内部的职责划分，按功能分包并单独分出 `store`，按十种常见变化给出解耦办法和不适用的情况。
- 待办和 RSS 示例改为分包工程，注释指南改用真实插件场景的正反例。
- 说明 `New` 读不到配置时如何创建依赖，RSS 示例改为在任务回调里读取配置。明确什么算一个功能，以及已有工程保持原结构。
- 插件从模板创建到商店提交，Adapter 从实例启动到事件与回执，按稳定版 SDK 更新用例。
- 移除独立的 `alonabot-wire-protocol`，将常见故障移至各组件技能。手动安装的用户请同步移走旧目录。

## AlonaBot 0.6.0-dev.0

### 2026-12-06

- 按 Core 标签 `v0.6.0-dev.0`（`787aafc`）迁移插件和 Adapter 示例，说明独立 AI 工具、类型化 RPC、HTTP 路由和配套 CLI 的资源生成流程。
- 协议排查按传输协议 2.0 更新握手诊断与工具派发字段，技能入口说明开发版与稳定版 v0.5.x 的适用范围。

## AlonaBot 0.5.0

### 2026-11-30

- 按 Core `v0.5.0` 核对三项技能，更新 Context 分类、PubSub、配置热更新、消息格式预检、引用快照和强制交互确认。
- 扩展页改用配套 WebUI 注入的公共资源，补充官方 QQ Adapter 入口与配置应用排查。

## AlonaBot 0.4.0

### 2026-11-27

- 插件技能补充随包资源、管理员组件管理、帮助菜单的插件与参数字段、Service 会话类型以及插件操作的缺省策略。
- Adapter 与协议技能按 `v0.4.0` 核对，协议排查补充包目录和包管理调用。开发参考链接已迁至官方文档站。

## AlonaBot 0.3.0

### 2026-11-23

- 插件和 Adapter 技能已按 AlonaBot 0.3.0 对齐，涵盖组件入口、SDK 消息、平台操作、测试和打包，以及官方组件各自的仓库入口。
- 新增 Claude.ai 技能打包与 Claude API 接入说明。

## AlonaBot 0.1-beta

### 2026-11-09

- 用 `scripts/skills.sh` 就可以检查技能格式和更新日期，无需安装 Go。

### 2026-11-08

- 首次提供插件、Adapter 和通信协议三个开发技能，可在 Codex 中使用，也可通过 Claude Code 插件市场安装。
