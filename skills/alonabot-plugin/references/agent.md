# 开发 AlonaBot Agent 组件

> AlonaBot 0.7.0 · 最后更新 2026-12-26

`role: agent` 是运行在 Core 进程体系内的独立 AI Agent 组件。它本质上仍是基于 `sdk.Plugin` 的 Go 组件，只是在 `plugin.yaml` 中声明 `role: agent`，对外提供模型与对话编排服务，并可与任何第三方插件协作。需要给现有 Agent 增加工具或钩子时仍做普通 `role: plugin`；需要自研或替换整个 Agent 编排引擎时才用 `role: agent`。

## 1. 建立工程与清单声明

在 Go module 外运行脚手架生成最小工程，或参考官方 [alonabot-agent](https://github.com/AlonaBot/alonabot-agent) 组织结构：

```fish
alonabot init alonabot-agent-custom --role agent
```

在 `plugin.yaml` 中声明 `role: agent`；如需在 WebUI 侧边栏展示人格、MCP、技能或任务等专属管理页，通过 `pages` 声明随包静态资源：

```yaml
id: alonabot-agent-custom
name: Custom Agent
version: 0.1.0
author: YourName
role: agent
description: Custom AI Agent component for AlonaBot.
source: github.com/owner/alonabot-agent-custom
icon: assets/icons/agent.svg
pages:
  dir: internal/pages/assets
  items:
    - {id: personas, title: Personas, icon: icons/personas.svg}
```

- 入口同样由 `package plugin` 导出 `New() *sdk.Plugin`，按 `alonabot-engineering` 拆分配置、模型适配、会话/轮次编排、工具调度与 `internal/store`。
- 配置项写入 `plugin_config_schema.json`，涉及模型选择、供应商模式切换或密钥时，速查锁定 SDK 的 `contracts/configschema/declaration.go`，善用 `condition`、`secret`、`options_from`、`slider`、`profile` 与 `reload: "hot"`。

## 2. Agent 核心服务契约（v0.7.0）

其他插件通过 `sdk/ai` 和 `sdk/agent` 以 `@agent/<服务名>` 目标调用当前激活的 Agent。具体字段与 Schema 见锁定 SDK 的 `docs/reference/agent/` 与 `sdk/agent`、`sdk/ai` 源码：

| 服务目标 | 对应 SDK 入口 | 用途 |
| --- | --- | --- |
| `@agent/ai.generate` / `@agent/ai.generate.stream` | `sdk/ai/llm.Generate` / `GenerateStream` | 同步与流式对话生成 |
| `@agent/ai.embed` | `sdk/ai/embed.Text` | 文本向量生成 |
| `@agent/ai.transcribe` / `@agent/ai.synthesize` | `sdk/ai/speech.Transcribe` / `Synthesize` | 语音转写与语音合成（注意配合 `media.Grant`） |
| `@agent/ai.rerank` | `sdk/ai/rerank.Documents` | 文档相关性重排 |
| `@agent/ai.decide` | `sdk/ai/decide.Ask` | `yes_no` / `choice` / `score` 结构化决策 |
| `@agent/agent.run` / `@agent/agent.run.stream` | `sdk/agent.Run` / `RunStream` | 完整 Agent 轮次执行（含工具循环与钩子） |
| `@agent/agent.context` | `sdk/agent.GetContext` | 读取人格、摘要、近期历史与模型配置（不触发 Run） |
| `@agent/agent.turn.*` | `sdk/agent/turn` | 主动对话轮次与自动交付句柄 |

尚未实现的模型子能力应按能力协商返回明确未支持错误，不要静默返回空结果。

## 3. 接入插件工具、钩子与开放的 Core 上报接口

- **发现与调用插件工具**：通过 `sdk/tool`（对应 Core 固定服务 `core.tool.list`、`core.tool.invoke`、`core.tool.confirm`、`core.tool.sync_operations`、`core.tool.operation_policies`）动态获取当前会话与用户允许的工具集合，遵循工具声明的权限、用户策略与确认链，并处理工具返回的 `deliveries` 与 `terminate` 标志。
- **调度插件钩子**：按 `sdk/agent/hook` 与 `sdk/agent/hook/compact` 发现并调用插件注册的提示词注入、响应/流式改写、工具调用前后拦截与上下文压缩钩子。
- **执行任务与模型用量上报（v0.7.0 开放契约）**：Core 的执行任务（`core.agent.execution`）与模型用量（`core.agent.usage`）固定服务对任意组件开放，不限制特定官方 ID。自定义 Agent 应按 `contracts/execution` 与用量契约上报运行中任务和 Token 用量，Core 与 WebUI 的执行监控和 `/usage` 模型用量页面即可开箱即用。
- **休眠兼容**：实现 `OnSleep` 处理 `STOPPING(IDLE)`，确保待处理的持久化状态落盘后再让出进程，或按需在清单声明 `sleep_capable: false`。

## 4. 热开发、验证与联调

1. **单元测试**：用本地 Mock Provider（`httptest`）验证流式分片、工具循环、工具拒绝/确认链、上下文隔离与用量上报，并发路径加 `go test -race ./...`。
2. **离线与热开发**：运行 `alonabot check .`、`alonabot test .`、`alonabot build .`；热调试时执行 `alonabot run . <配套插件目录...> --data-dir <dir> --log-level debug`，源码、`plugin.yaml`、`pages.dir` 与配置改动均自动热重载。
3. **联调闭环**：按[全自动化开发、热调试与真实联调](autopilot-e2e.md)执行——先用 `--console` 或 `POST /api/v1/debug/events` 跑通对话与工具调用；询问用户一次是否做真实联调，同意后同步验证聊天平台的真实流式/卡片/按钮输出与 WebUI `/usage`、扩展页表现。
