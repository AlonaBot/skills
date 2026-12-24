# 从交互选择 SDK 调用

以下片段放在 `New` 注册阶段，`p` 是根插件。包名除标准库外均相对 `github.com/AlonaBot/AlonaBot/sdk/`。回调收到的 `c` 带本次调用的取消、身份和权限。调用结束后不保留它。用 `go doc` 核对项目实际依赖中的签名。

## 命令、事件和权限

固定动作优先用[命令](https://alonabot.github.io/docs/tutorial/commands)，子命令共用 `p.Group("todo")`，结构体的 `arg:"text,raw"` 接收剩余原文。普通聊天用[匹配规则](https://alonabot.github.io/docs/advanced/matching)。例如只响应普通文本中的特定问候，避免命令已经回复后再发一次。

```go
p.OnMessage().Rule(rule.NotCommand()).Handle(func(c *sdk.MessageContext, e *message.CreatedPayload) error {
	if len(e.Chain) != 1 {
		return nil
	}
	text, ok := e.Chain[0].(message.TextSegment)
	if !ok || text.Text != "ping" {
		return nil
	}
	return c.Reply("pong")
})
```

全局配置操作在路由声明 `p.Command("refresh").Permission(permission.Admin).Handle(refresh)`。群管理可按产品规则使用 `permission.ChatAdmin.Or(permission.Admin)`，`Or` 表示任一满足，`And` 表示同时满足，可以嵌套。`permission.Anyone.Or(...)` 等于任何人，累加条件时从第一项实际权限开始。`permission.User` 要求可信身份，`Anyone` 放开身份要求。只在部分操作提权时用 `c.Has`，另查记录是否属于当前会话或用户。测试越权时检查数据仍在。见[权限](https://alonabot.github.io/docs/advanced/permissions)。

[多轮交互](https://alonabot.github.io/docs/tutorial/conversation)在 `c.Continue` 回调里提示并用 `ContinuationContext.Wait` 等下一次输入，处理超时和取消，再从返回的新上下文读回答。删除前重新核对操作者、目标与当前状态。固定选项可用[按钮](https://alonabot.github.io/docs/advanced/buttons)传记录 ID，避免用显示文字定位。长期草稿写入存储，进程重启后允许继续。

## 发送及失败

- 原会话文字回复直接 `return c.Reply(c.T("saved"))`。需要回执用 `c.Send`，指定会话用 `c.SendTo`。后台任务用 `send.To(c, sid, content)`，纯文字用 `send.Text`。保存订阅时取 `c.Session()`，跨会话发送先核对授权。手工构造 `message.SID(instanceID, chatType, chatID, threadID)` 时保留线程。用户标识 `message.UID(adapterID, externalUserID)` 与会话用途不同。
- 富消息先查 `send.MessageFormats`，按平台组合能力规划。即使预检成功也要处理发送错误。有部分结果时逐项看 `PartResults`，记录已经接受的平台 ID，未知结果先向平台核对。编辑和撤回使用原会话与平台消息 ID 构造 `message.Ref(sid, platformID)`，再按 `send.Edit`、`send.Delete` 签名操作。详见[消息](https://alonabot.github.io/docs/advanced/messaging)、[媒体](https://alonabot.github.io/docs/advanced/media)与[历史](https://alonabot.github.io/docs/advanced/history)。
- 需图片时先查[渲染](https://alonabot.github.io/docs/advanced/render)能力。媒体令牌按授权作用域使用，长期留存先取得可保存的内容。凭据、媒体临时地址和用户私聊正文留在业务所需范围内。

## 谁调用这个能力

**另一个插件需要结果**时用[类型化 RPC](https://alonabot.github.io/docs/advanced/services)。双方共享具名参数、结果与声明。下例在包级定义声明，在 `New` 调用 `registerLookup(p)`，将服务名和主题名中的 `alonabot-plugin-todo` 换成提供方的 manifest ID，替换允许的消费者 ID。`caller` 来自 `sdk/permission/caller`，省略 `Permission` 时只有 Core 和本插件能调用。调用方在自己的处理函数中执行 `result, err := lookup.Call(c, Query{Topic: "todo"})`，先处理调用错误，再判断业务结果。

```go
type Query struct { Topic string `json:"topic"` }
type Answer struct { Found bool `json:"found"` }

var lookup = rpc.JSON[Query, Answer]("alonabot-plugin-todo/lookup")

func registerLookup(p *sdk.Plugin) {
	p.RPC(lookup).Permission(caller.ID("alonabot-plugin-consumer")).Handle(
		func(_ *sdk.RPCContext, q Query) (Answer, error) {
			return Answer{Found: q.Topic == "todo"}, nil
		})
}
```

只广播已发生的事实时用 `topic := pubsub.Topic[Changed]("alonabot-plugin-todo/changed")`，订阅方 `p.Subscribe(topic).Handle(onChanged)`，发布方提交成功后调用 `topic.Publish(c, change)` 并处理错误。发布成功仅表示事件已提交，若必须知道对端执行结果，用 RPC。

**浏览器或外部系统发起请求**时用 `p.HTTP(http.MethodGet, "/status").Handle(http.HandlerFunc(status))`，默认只接受本插件页面的请求（`request.OwnPage`）。条件来自 `sdk/permission/request`：任何管理会话用 `request.WebUI`，按请求头验证的回调用 `request.Check(fn)`，公开入口用 `request.Anyone` 并在处理函数中验证来源后才写入。管理登录通过的请求可用 `web.AdminGrant(r)` 读取管理授权。页面放在独立目录，在 `plugin.yaml` 的 `pages` 声明，用 `AlonaBot.request` 调用接口，见[HTTP 指南](https://alonabot.github.io/docs/advanced/http)。测试未授权请求没有副作用。

**模型选择调用**时单独用 `p.Tool` 注册，声明输入、描述、实际副作用，并**必须**用 `.Permission(...)` 写明允许的调用方，例如 `caller.ID("@agent").And(permission.Admin)`，允许所有调用方用 `caller.Any`。读取静态帮助可设 `tool.ReadOnly`；发消息、写数据要声明相应效果。Agent 侧按[工具流程](https://alonabot.github.io/docs/advanced/tools)发现工具、授权、处理确认后调用。缺少真实用户或会话时，依赖身份的操作应明确拒绝。仅需生成文字用 `sdk/ai/llm` 的 [llm.Generate](https://alonabot.github.io/docs/advanced/llm)，向量、重排、语音和判断用 `sdk/ai` 下的 `embed`、`rerank`、`speech`、`decide`，需要完整 Agent 行为用 [agent.Run](https://alonabot.github.io/docs/advanced/agent-sdk)，让 Agent 在会话中自动回复用 `sdk/agent/turn` 的 `turn.Run`。流式输出中断要保留已发内容，按需查[钩子](https://alonabot.github.io/docs/advanced/agent-hooks)。

## 生命周期与维护

`New` 只装配声明。`OnConfigLoad` 转换旧配置，`OnStart` 校验配置和加载数据，期间打开的临时资源在返回前关闭，因为启动失败时 `OnStop` 可能不会执行。`OnReady` 完成准备。需要主动调用 Core 的常驻工作，以及要由 `OnStop` 关闭的连接，都放 `OnActivated`，此时处理函数可并发执行。收到取消就退出，避免等待 `OnStop` 才退出导致停机互等。见[生命周期](https://alonabot.github.io/docs/internals/lifecycle)。

周期固定用 `p.Every("poll", interval).Handle(poll)`，每人独立提醒用 `task.New[Reminder]("remind")` 配合 `p.OnTask` 注册，按稳定业务键调用声明的 `At`、`Every` 或 `Cron`，核对修改和取消后只留下预期实例。见[任务](https://alonabot.github.io/docs/advanced/schedule)。只有组件管理功能才需要[安装接口](https://alonabot.github.io/docs/advanced/packages)，调用 `packages.Install` 后同时检查影响范围、返回信息和错误，先确认用户授权及真实来源。
