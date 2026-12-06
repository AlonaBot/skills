---
name: alonabot-adapter
description: 为 AlonaBot v0.6.0-dev.0 接入聊天平台、修改或排查 Adapter 时使用，涵盖实例、事件与游标、媒体、发送编辑撤回、平台动作和账号配置页面。
compatibility: AlonaBot 0.6.0-dev.0；Go 1.27.1+；可读取配套 AlonaBot 源码或 Go module 缓存。
metadata:
  alonabot-version: "0.6.0-dev.0"
  updated: "2026-12-06"
---

# 开发 AlonaBot Adapter

> AlonaBot 0.6.0-dev.0 · 最后更新 2026-12-06

先核对工程使用的 SDK，再读对应源码的 `sdk/adapter/`、`sdk/message/` 与 `examples/devbot/adapter/`。本技能以 Core 标签 `v0.6.0-dev.0` 为准。仍在稳定版 v0.5.x 上开发时，沿用对应 SDK 的技能修订和示例。官方参考实现位于独立仓库 `AlonaBot/alonabot-adapter-telegram`、`AlonaBot/alonabot-adapter-onebot11`。

## 工程与入口

用 `alonabot init ./alonabot-adapter-example --role adapter --adapter-id example` 创建工程。`plugin.yaml` 声明 `role: adapter` 与平台类型 `adapter_id`；实例配置放 `adapter_config_schema.json`。市场 ID 使用 `alonabot-adapter-` 前缀、单连字符分词。

入口包导出 `New()`，返回实现 `adapter.Adapter[I]` 的具体类型或该接口，独立进程 `main` 调用 `sdk.RunAdapter(New())` 并处理错误。同一包的账号实例由一个进程承载。

| 接口 | 开发版契约 |
| --- | --- |
| `Adapter[I].Registry() *adapter.Registry[I]` | 用 `adapter.NewRegistry[I](adapterID)` 登记同类型实例的格式、扩展、权限、事件和动作 |
| `Adapter[I].Start(context.Context, adapter.StartRequest, adapter.Core) (I, error)` | 解析配置、验证账号、启动接收后返回 |
| `Instance.Account() adapter.Account` | 已验证账号 |
| `adapter.TextSender` 等片段接口，或 `adapter.ChainSender` | 实现实际支持的标准发送；目标是会话字符串 |
| `Instance.Stop(ctx) error` | 返回前停止接收，结束实例 goroutine |
| `adapter.MediaSource` | 按平台 fileID 分块读取入站媒体 |
| `adapter.Editor`、`adapter.Deleter` | 编辑、撤回；按能力实现可选接口 |
| `adapter.NodesReader` | 读取合并转发节点 |
| `adapter.CommandSynchronizer`、`adapter.CommandMenuController` | 命令菜单同步与按 scope 管理 |

## HTTP 路由与账号配置页

将旧 `adapter.HTTPProvider` 和 `adapter.HTTPRoute` 迁至 `adapter.HTTPRegistrar` 与 `web.Route`。SDK 每次启动同步调用 `RegisterHTTP`，返回后登记器冻结。以下方法用已实现的 `a.configPage` 处理账号配置页：

```go
// RegisterHTTP 登记账号配置页。
func (a *platformAdapter) RegisterHTTP(routes web.Registrar) {
    web.Register(routes, web.Route{
        Method:      http.MethodGet,
        Path:        "/setup",
        Handler:     http.HandlerFunc(a.configPage),
        PageTitle:   "Account setup",
        PagePurpose: web.PageInstanceConfig,
    })
}
```

从 `sdk/web` 导入 `web`。Core 按 `/plugins/<Adapter 包 ID>` 代理，路由跟随组件 Session，账号停止时仍可打开配置页。每个 Adapter 可登记一个带标题的 GET 配置页，零值 `Auth` 要求 Core 管理会话。其他路由需要平台凭证时用 `web.AuthPlatformToken`，由 Adapter 校验 Core 保留的 `Authorization`。

页面通过 WebUI 注入的 `window.AlonaBot.getConfigContext` 读取配置上下文，通过 `completeConfig({patch})` 回填表单，用户保存后生效。HTML 只引用业务资源，二维码用 `AlonaBot.renderQRCode`。桥协议见 [Adapter 账号配置页面](https://alonabot.github.io/docs/develop/adapter#账号配置页面)。

## 事件与媒体

- 事件使用 `message.Event`。`Session` 由 `message.SID(adapterID, chatID, threadID)` 构造，实例身份与当前 Core 绑定一致；事件 `ID` 交给 Core 分配。Actor 提供平台身份和权限，由 Core 计算有效权限。
- 从 `StartRequest.Cursor` 恢复。每条事件携带处理后的游标，等待 `Core.Deliver` 返回后处理下一条；`accepted=false` 表示队列满且游标已保存，继续推进。没有事件时用 `SaveCursor`。
- `StartRequest.ConfigJSON` 含凭证，解析错误只报告字段与原因；日志、错误和事件省略凭证明文。
- 实现 `ReadPlatformFile` 提供入站媒体，单次读取 1 B～1 MiB。出站用 `Core.ReadMedia`；需要平台可抓取 URL 时用 `Core.MediaURL` 取得临时地址。
- 不可恢复故障调用 `Core.ReportFailure`。连接恢复按平台协议处理；已提交的发送保留原结果，避免重连后重复发送。

## 声明与发送

- 使用片段发送接口时，SDK 先规划整条 Chain，再按顺序调用平台。接管 `SendChain` 时，先校验并规划物理操作，无法表达的组合在副作用发生前返回 `errcode.Unsupported`。用 `adapter.NewReceipt(to, instanceID)` 按零基顶层片段下标记录每个物理回执，并保留部分成功的回执和错误。
- 撤回按输入顺序保留各项结果，遇平台失败或结果未知后停止，余项标为 `PartNotAttempted`。编辑返回完整回执及错误。
- 用 `message.DefineExtension[T]` 定义扩展，再用 `Registry.Messages(adapter.Handle(definition, (*Instance).SendExtension))` 绑定实例方法。事件用 `event.Define[T]` 后交给 `Registry.Events`，动作用 `action.Define[P, R]` 和 `Registry.Actions(adapter.HandleAction(definition, handler))`。插件侧共享这些定义，从 Go 类型推导 Schema。
- 平台权限和扩展事件完整名带 `<adapter_id>.` 前缀，后缀使用小写字母、数字与下划线。权限隐含关系可指向同平台权限或 `chat_admin`，保持无环。
- 给插件复用的权限、事件、动作放在轻量声明包，避免链接 Adapter 运行时。注册表的能力逐项对应已实现行为。

## 开发验证

使用与 SDK 源码配套的 `alonabot` CLI。旧工程如含 `sdk/genimpl` 导入与生成文件，移除后用配套 CLI 重新构建。

```fish
alonabot check ./alonabot-adapter-example
alonabot test ./alonabot-adapter-example
alonabot run ./myplugin ./alonabot-adapter-example --data-dir ./data
```

`test` 验证 Adapter 进程准备，保持零平台实例。`run` 的账号实例从数据目录的 `core_config.json` 中读取。平台测试用本地模拟服务和假的 `adapter.Core`，检查账号验证、游标续接、队列满、媒体、部分发送成功、Stop 后停止交付。

运行中可用 `alonabot adapter instance list`、`alonabot adapter actions <instance>` 发现实例及操作，再按返回的 Schema 联调。`sdk/debug` 和 `plugintest.Connect` 可连接已认证的 Core。调用平台动作会产生实际副作用，沿用用户授权范围。交付中区分模拟服务与真实账号的验证结果。

## 格式预检与引用快照

- 标准格式的支持情况来自发送方法与冻结后的注册表。用 `Registry.Support` 补充格式来源和限额，`Registry.WithCombinations` 声明编排规则；省略的格式查询可能为 unknown。
- 用 `Registry.WithCheck` 登记可选的只读回调 `func(I, context.Context, string, message.Chain) (message.SupportStatus, *errcode.Error)`，仅检查消息和授权元数据。决定组合的元数据不足时返回 unknown，发送路径同样执行这些规则。
- 入站 `message.ReferenceSegment.Snapshot` 可携带原消息 `ForwardItem`，来源属于同一目标；Core 授权快照媒体，出站省略快照。
- 官方 QQ 实现见 `AlonaBot/alonabot-adapter-qq`。
