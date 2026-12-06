# SDK 用法

> AlonaBot 0.6.0-dev.0 · 最后更新 2026-12-06

## 按回调选择 Context

命令与文本匹配用 `CommandContext`；事件与按钮用 `EventContext`；规则用 `RuleContext`；普通与流式 RPC 用 `RPCContext`；AI 工具用 `ToolContext`；任务用 `TaskContext`；PubSub 用 `SubscriptionContext`；入站 Hook 用 `PreEventContext`；出站 Hook 用 `BeforeSendContext`、`AfterSendContext`；延续用 `ContinuationContext`。均实现 `context.Context`。任务和订阅用显式目标，`Wait` 放在延续里；回调结束后绑定客户端失效。

## 格式查询、预检与确认

- `sdk.DescribeMessage(c, session, sdk.Via(instance))` 返回格式、扩展与组合规则；`sdk.CheckMessage(c, session, content, sdk.Via(instance))` 返回支持状态与错误，未知状态保留到实际发送校验。
- 发送和编辑回执保留原始片段下标；需要严格对应时传 `sdk.RequireOriginalSegmentIndexes()`，BeforeSend 改写消息链会在发送前被拒绝。保留部分回执和全部错误。
- 入站 `message.ReferenceSegment.Snapshot` 可携带原消息 `ForwardItem`，含原文、来源与时间；出站省略快照。
- `tool.ConfirmRequired(c, operation, summary, effect)` 在策略 allow 时也要求可信交互用户确认，deny 优先拒绝；确认成功后执行副作用。
- 扩展页只引用业务资源，公共样式和脚本由配套 WebUI 注入，通过 `window.AlonaBot` 调用；页面相对路径用 `document.baseURI` 解析。

## 注册与参数

| 需求 | 写法 |
| --- | --- |
| 命令与分组 | `p.Command("hello").Menu().Description("Say hello").Handle(h)`、`p.Group("note").Command("add")` |
| 文本与原始消息 | `p.Regex(expr)`、`p.Keyword(patterns...)`、`p.StartsWith(...)`、`p.EndsWith(...)`、`p.FullMatch(...)`、`p.Raw()` |
| 事件 | `p.On(sdk.MessageCreated).Handle(h)`，可接收类型化 payload |
| Hook | `p.PreEvent(sdk.MessageCreated)`、`p.BeforeSend()`、`p.AfterSend()` |
| HTTP | `web.Register(p, web.Route{Method: http.MethodGet, Path: "/status", Handler: http.HandlerFunc(h)})` |
| 静态任务 | `p.Every("tick", time.Minute).Handle(fn)`、`p.Cron("daily", expr).Timezone(tz).Handle(fn)` |

每个 builder 恰好以 `Handle` 或其等价入口结束一次。文本、事件和 Hook 默认生成 route ID；同类重复或模式会变化时用 `.ID("stable-name")` 固定身份。`Sub` ID 保留逻辑归属，命令路径通过 Group 显式增加前缀。

命令 Handler 首参为 `*sdk.CommandContext`，返回 `error` 或 `(message.Content, error)`。位置参数支持 `string`、`int64`、`int`、`float64`、`bool`、`sdk.UserID`、`*message.ImageSegment`、`message.Chain`、`time.Duration`，具体绑定以 `sdk/arguments.go` 为准。源码参数名由构建工具记录，可用 `.Args(...)` 显式覆盖；`Optional`、`RawTail` 在 builder 上设置。

多个可选参数可改用一个结构体：字段顺序决定位置，`arg:"name"` 指定名字，指针表示可选，`default:"…"` 指定默认值，末字段 `arg:",raw"` 接收尾部。结构体方式独立使用。

`c` 提供 `Text()`、`Event()`、`Match()`、`Has(p)`、`Config()`、`T(...)`、`Reply(...)`、`Send(...)`。命令与文本匹配默认要求 `sdk.User`，可用 `.Permission(sdk.Anyone)` 等显式设置；优先取路由、最近组、外层组的权限。事件默认空权限集合。

## 消息与句柄

- 内容用 `sdk/message`：`message.Text`、`ImageURL`、`Mention`、`Quote` 或 `message.Chain`。自动回复返回 `(message.Content, error)`；nil 和空 Chain 表示无回复。
- `c.Reply(text)` 返回 error；需要回执用 `c.Send(content)`。跨会话用 `c.SendTo(sid, content)`，后台用 `sdk.Send(ctx, sid, content)`；`sdk.Via(instanceID)` 指定实例。
- 会话字符串格式 `<adapter_id>:<chat_id>[#<thread_id>]`，用 `message.SID` 构造并转义，`ParseSID` 拆解。用户身份用 `message.UID`。
- 消息句柄格式 `<sid>/<platform_message_id>[@<instance>]`，用回执 `Ref()`、`Refs()` 或 `c.Event().Ref()` 取得；手动构造用 `message.Ref`。编辑用 `c.Edit(ref, content)`，引用用 `message.Quote(ref)`，撤回签名查 `sdk/delete.go`。
- 错误通过 `errcode.Of(err)` 检查；发送或编辑返回 error 时保留非空回执。入站媒体用 `media.Open(ctx, source)`，其余操作按需查看 `sdk/media/`。

## HTTP 路由

把旧 `p.Route(...)` 声明迁至 `web.Register`，根包的 `sdk.AdminGrant` 改用 `web.AdminGrant`。在构造期向插件或子插件登记路由，路径相对于 Core 的 `/plugins/<组件包 ID>`。零值 `Auth` 要求 Core 管理会话。公开回调可按协议使用 `web.AuthCallbackState`、`web.AuthCallbackSignature` 或 `web.AuthCallbackNonce`，由 Handler 完成相应校验。`PageTitle` 将页面加入目录，`web.AdminGrant(r)` 读取本次 HTTP 请求的管理凭证。

## 类型化 RPC 与 PubSub

旧 `sdk/service` 迁至 `sdk/rpc`，将 `Serve`、`ServeStream` 和 `*sdk.ServiceContext` 分别更新为 `rpc.Register`、`rpc.RegisterStream` 和 `*sdk.RPCContext`。类型声明与服务目标绑定，注册和调用共用声明：

```go
type Query struct { Name string `json:"name"` }
type Result struct { Text string `json:"text"` }

var lookup = rpc.JSON[Query, Result]("example/lookup")

func register(p *sdk.Plugin) {
    rpc.Register(p, lookup).Access(rpc.AccessPublic).
        Handle(func(c *sdk.RPCContext, q Query) (Result, error) {
            return Result{Text: q.Name}, nil
        })
}
```

导入 `sdk/rpc`。示例提供方的 manifest ID 为 `example`，调用方共享声明后用 `lookup.Call(c, input)`。只在提供方使用的声明可用 `/lookup` 按实际插件 ID 绑定，调用时使用完整目标。默认 `rpc.AccessPrivate`，也可按实际调用方使用 `rpc.AccessAllowlist` 或 `rpc.AccessPublic`。用 `rpc.Discover(ctx, rpc.Filter{...})` 查询可见声明。

JSON 类型使用包级具名非泛型类型，Schema 由构建工具推导；版本通过 `SchemaVersion() uint32` 声明，默认 1。Protobuf 方法用 `rpc.Proto`。

- 流式 RPC 用 `rpc.StreamJSON[In, Delta, Out]` 和 `rpc.RegisterStream` 登记，Handler 接收 `*sdk.RPCContext` 和 emit 回调。调用 `.Call(ctx, in, onDelta)`，分别处理增量、最终结果和错误。
- PubSub：`pubsub.Define[T]("plugin-id/event")` 声明，`pubsub.Subscribe(p, event).Handle(fn)` 订阅，`event.Publish(c, payload)` 发布。PubSub 为非持久广播；回调串行执行，发送时显式给出会话。

生成帮助菜单时，用 `command.List(c)` 列出当前 Actor 在默认 Target 中可用的命令。按 `PluginID` 分组，展示调用语言下的 `PluginName`、`PluginDescription` 和命令 `Description`；根据 `Params` 的 `Name`、`Optional`、`Variadic` 显示用法。

RPC 和工具 Handler 的 `c.User()`、`c.Session()`、`c.ChatType()` 沿用 Core 提供的真实入站上下文；没有真实入站事件时 `ChatType()` 返回 `message.ChatUnspecified`。

## AI 工具

将旧 RPC builder 上的 `.Tool(...).Effect(...)` 迁为独立 `tool.Register` 声明。同一能力还需对外提供普通 RPC 时，继续用 `rpc.Register` 单独登记。下例在构造期登记工具，复用上文的具名 JSON 类型：

```go
tool.Register(p, tool.Tool[Query, Result]{
    Descriptor: tool.Descriptor{
        Name:          "lookup",
        Description:   "Look up an entry by name",
        DefaultPolicy: tool.DefaultAllow,
        Effect:        tool.ReadOnly,
        Access:        tool.AccessAllowlist,
        Allowlist:     []string{"@agent"},
    },
    Handler: func(_ *sdk.ToolContext, q Query) (Result, error) {
        return Result{Text: q.Name}, nil
    },
})
```

工具短名在根插件及子插件间唯一，持久身份为 `plugin_id/name`。根据访问范围给调用方授权，省略 `Access` 时仅本插件可调用。用 `tool.List(ctx)` 发现可用工具，在有效 Handler 内用 `tool.Invoke(c, name, arguments)` 调用并保留 JSON 结果和错误。

`tool.Confirm(c, operation, summary, effect)` 检查插件自身操作的策略。缺省 `allow` 直接返回 nil；`confirm` 请求聊天用户确认；`deny` 返回 `PERMISSION_DENIED`。注册 Agent 工具时声明的 `tool.DefaultConfirm` 单独生效。

## 组件管理

在活跃 Handler 内使用 `sdk/packages`。Core 只有在原始消息的 Actor 为 Core 管理员时才执行。`packages.List(c)` 按 ID 列出已安装组件。`packages.Install(c, "owner/repo")` 从 GitHub Release 安装组件，视为管理员确认来源信任与同类替换。发生错误时仍须保留函数返回的安装信息与受影响对象。

## 任务与 Agent 扩展

- 动态任务：`task.Define[Args](name)`、`task.On(p, typ).Handle(fn)`，调用 `typ.At/Every/Cron(ctx, ..., args, opts...)`。`task.Key` 指定可替换实例，`typ.Cancel` 取消，`typ.List` 查询。静态任务可用 `task.Pause/Resume/Status` 管理。
- 模型生成：`llm.Generate`、`llm.GenerateStream` 调用 `@agent` 的 `llm.generate`，需要管理员授予插件访问权。
- Agent 运行：`agent.Run`、`agent.RunStream`；生命周期扩展使用 `sdk/agent/hook`，持久 goal 使用 `sdk/agent/goal`。选用前读 Core 源码的 `docs/agent/reference/agent/` 中对应参数和权限。
- 会话数据用 `conversation.Append/List/Clear`；平台动作用 `sdk/action`；按钮用 `sdk/button`。从对应分类包读取实际签名。

## Manifest

作者填写 `id`、`name`、SemVer `version`、`source`，按需填 `description`、`author`、`role`、`icon`、依赖与 `prepare_effects`。构建字段由 CLI 补齐。

市场 ID 按角色使用 `alonabot-plugin-`、`alonabot-adapter-`、`alonabot-agent-`、`alonabot-webui-` 前缀，后缀以单连字符分词，最长 64 字符。本地 ID 为 `^[a-z][a-z0-9_-]{0,63}$`。依赖引用实际组件 ID。

可按重启语义恢复且没有独立后台活动的 plugin/agent 可声明 `sleep_capable: true`；需持续运行的组件保持常驻。发布归档用 `alonabot pack` 生成。插件根目录 `assets/` 原样进入归档；在已就绪的 Handler 或生命周期回调中用 `sdk.PackageDir(ctx)` 找到文件。`alonabot run`、`alonabot test` 与 `plugintest` 使用工程目录；直接使用库模式时为空串，由调用者提供资源路径或备用资源。跨重启的数据写入 `sdk.PluginDataDir(ctx)`。
