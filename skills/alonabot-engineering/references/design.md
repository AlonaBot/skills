# 职责划分与分包

先定功能归哪个组件，再定代码归哪个包。每份代码只有一个改动理由，依赖只朝一个方向。

## 功能归哪个组件

| 需求 | 归属 | 其他组件怎么用 |
| --- | --- | --- |
| 命令、定时推送、网页回调等业务 | 插件 | 用 RPC 取结果，用发布订阅收通知 |
| 收发平台消息、编辑撤回、平台专有操作 | Adapter | 插件导入 Adapter 公开的动作、事件和权限声明 |
| 让模型查询或操作某项业务 | 拥有该业务的插件，用 `p.Tool` 注册 | Agent 按访问范围发现并调用 |
| 模型接入、对话历史、上下文压缩 | Agent（`role: agent`） | 插件调用 `llm.Generate` 或 `agent.Run`；任意 Agent 可向 Core 上报执行任务与模型用量 |
| 通用管理界面与设置控制台 | WebUI（`role: webui`） | 仅调用 `/api/v1`、`/api/auth/` 与通用扩展页挂载，不硬编码特定插件业务 |
| 单个插件/Agent 的专属管理页面 | 所属插件或 Agent（`plugin.yaml` 的 `pages`） | 由 Core 动态挂载到 WebUI，不侵入通用 WebUI 代码 |
| 身份与权限计算、配置保存、任务调度、组件启停 | Core | 通过 SDK 使用，组件里不重做一份 |

拿不准时换掉一边再看。换成另一个聊天平台后仍然需要的，归插件。只因某个平台的接口才存在的，归 Adapter。

例：RSS 插件要确认操作者是不是 Telegram 频道管理员。频道成员由 Telegram Adapter 查询，它公开类型化动作，插件调用动作后自己决定能否订阅。反例是插件配置里再填一份 Bot Token 直接请求 Telegram，凭据、限流和错误处理从此有两份。

## 插件内部怎么分

开始保存数据，或出现第二个功能时，就使用下面的结构。只有一个无状态功能时留在 `plugin.go`。这两个条件能直接数出来，不需要预测插件以后会不会变大。

围绕同一份数据的命令、按钮和任务算一个功能。`/todo set`、`/todo show`、`/todo done` 都操作待办，是一个功能。到点提醒有自己的时间和任务，是第二个功能。都没有数据时，按用户能否单独停用来分，例如“问候”和“掷骰子”是两个功能。

已有工程保持原来的结构。新功能放进新的功能包，它的数据读写放进现有的存储位置，没有时新建 `internal/store`。改到的旧代码只做本次需要的修改，搬动其他文件前先征得用户同意。

```text
plugin.go              New：创建共享依赖，注册各功能
internal/todo/         功能一
  handler.go           命令入口
  todo.go              业务规则
internal/remind/       功能二
  task.go              定时任务入口
  remind.go            业务规则
internal/store/        全插件共用的持久化
  migrations.go        使用数据库表时登记迁移
  todo.go
  remind.go
```

先按功能分包，功能内部用文件区分层次。`store` 不跟着功能拆，因为一个插件只有一个受管数据库，迁移也只能在根插件上登记一次。多个功能共用的外部服务客户端同样单独成包，例如 `internal/github`。

| 位置 | 负责 | 交给别处 |
| --- | --- | --- |
| `plugin.go` | 创建依赖、登记迁移、调用各功能的 `Register` | 业务判断 |
| `handler.go`、`task.go` | 读参数、身份和配置，声明权限，发送消息，选翻译 | 能否执行、结果是什么，交给业务文件 |
| 业务文件 | 业务规则、状态变化、多步操作的顺序 | 参数里只出现 `context.Context` 和业务类型，回复交给入口 |
| `internal/store` | 键名、表结构、编解码、事务 | 业务规则 |
| 外部客户端包 | 请求、鉴权、把对方的数据转成自己的类型 | 何时调用、失败后怎么办 |

依赖方向是 `plugin.go` → 功能包 → `store` 和外部客户端。遵守三条：

- 入口只有“读出来、回复”或“存进去、回复”时，直接调用 `store`。一旦出现判断，就写进业务文件。这样不会产生只转发的函数。
- 功能需要另一个功能的数据时，调用对方业务文件里的导出函数。例如提醒功能调用 `todo.Current`，由它决定“已完成的不算”。直接读 `store.LoadTodo` 会让这条规则出现两份。
- 两个功能互相需要时，把共同的部分移成第三个功能包，或由 `plugin.go` 把一方的函数传给另一方。

完整可运行的待办工程见 `alonabot-plugin` 技能的“从问候到持久化待办”。

### 依赖从 New 传入

反例：客户端放在包级变量里，后启动的实例会改掉前一个实例的客户端，测试之间也互相影响。

```go
var client *http.Client

func Init(c *http.Client) { client = c }
```

`New` 创建依赖并传给使用者，锁、缓存和游标等可变状态放进这时创建的结构体。

```go
func New() *sdk.Plugin {
	p := sdk.NewPlugin()
	client := &http.Client{}
	feed.Register(p.Sub("feed"), client)
	release.Register(p.Sub("release"), client)
	return p
}
```

`New` 执行时配置还没有准备好，此时调用 `p.Config()` 会 panic。客户端创建时不带配置，处理函数用 `c.Config()` 取出本次调用的值再传进去，配置更新后也会自动用上新值。

```go
// Register 登记搜索命令，client 不保存凭据。
func Register(s *sdk.SubPlugin, client *Client) {
	s.Command("search").Handle(func(c *sdk.CommandContext, args searchArgs) error {
		title, err := client.Search(c, c.Config().String("search_token"), args.Query)
		if err != nil {
			return err
		}
		return c.Reply(title)
	})
}
```

必须长期保持的连接，在 `OnActivated` 里读配置并打开，保存到 `New` 创建的结构体，在 `OnStop` 里关闭。这时处理函数可能已经在执行，结构体要用锁保护连接，并处理连接尚未打开的情况。

`store` 不需要保存连接。`kv`、`sqlitedb` 和 `gormdb` 都按传入的 `ctx` 找到当前插件的数据库，写成接收 `ctx` 的函数即可。包级只留常量、编译好的正则和 `pubsub.Topic` 这类不变的声明。

## Adapter 内部怎么分

Adapter 按消息流向划分。小 Adapter 每块一个文件，某一块需要多个文件时升为子包。

| 部分 | 负责 | 交给别处 |
| --- | --- | --- |
| 实例 | 账号、连接、启动停止、交付事件和游标 | 消息内容的转换 |
| 入站 | 平台数据转成 AlonaBot 事件 | 网络请求和游标提交 |
| 出站 | 规划物理消息、判断不支持的组合、生成回执 | 连接管理 |
| 平台客户端 | 请求、鉴权、平台数据结构 | AlonaBot 的消息类型 |
| 公开声明包 | 给插件用的动作、事件和权限声明 | 导入前面四部分 |

实例调用其余各部分，出站调用平台客户端，入站只依赖平台数据结构。把数据结构与发请求的代码分成两个文件，升为子包时入站就不用导入客户端。入站写成“输入原始数据、返回事件”的函数后，用保存下来的平台数据就能验证。游标由 SDK 保存，不需要 `store`。

## 什么时候引入接口

先传具体类型。出现第二个真实实现时，由使用方定义它需要的最小方法集。`parseFeed(r io.Reader)` 让 HTTP 响应体和 `strings.NewReader` 共用解析逻辑，直接使用标准库的小接口。反例是给唯一的 `store` 套一个 `Repository` 接口，每加一个字段都要改接口、实现和模拟三处。

注意区分**「善用平台原生声明特性」与「过度设计」**：采用 AlonaBot 已内建的声明式能力（如 Schema 的 `condition`、`options_from`、`template_list`、`slider`、`editor_mode`、`profile`，以及 `sdk/render`、`sdk/button`、`sdk/continuation`、工具权限与确认链）是在减少自研胶水代码并直接提升用户体验，应先查锁定 SDK 源码并积极选用；真正要避免的是凭空造不必要的抽象层与自研框架。

### Agent 与 WebUI 分层要点

- **Agent 组件**：将供应商协议适配、轮次编排与工具循环、会话/记忆持久化（`internal/store`）以及扩展页静态资源分开，保持核心编排不耦合单一模型厂商，并遵循 Core 开放的执行任务与用量上报契约。
- **WebUI 组件**：优先做纯静态前端（仅依赖 Core `/api/v1`）；确需服务端聚合或偏好持久化时才加轻量 Go 后台（`/plugins/<id>/*`），并明确前后端契约与 `admin_api_min_major` / `admin_api_max_major` 兼容范围。

变化已经发生、需要选择解耦办法时，读 `patterns.md`。

## 依赖与兼容

先核对 SDK、标准库和现有依赖。需要新依赖时，说明现有方案缺口、候选库维护成本和替代方案，按项目授权添加，并核对 `go.mod`、`go.sum` 的实际变化。改内部签名时同步调用方。已发布的命令、配置键、存储格式和平台动作先考虑老用户如何升级。

## 完成前核对

运行 `go list -f '{{.ImportPath}}: {{join .Imports " "}}' ./internal/...`，逐项确认：

- `internal/store` 没有导入任何功能包。
- 业务文件的函数签名里没有 `*sdk.CommandContext` 等入口类型。
- 键名、SQL 和 `gorm` 只出现在 `internal/store`。
- 包级变量在启动后都不会改变。
- 每个中间函数至少做了一个判断或转换，否则删掉它。
