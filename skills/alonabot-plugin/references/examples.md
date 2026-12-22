# 从问候到持久化待办

用官方模板创建新项目，保留 `projectFiles`、`component.FromFS` 和 `New` 的返回值。在 `New` 内用下列注册替换 hello。示例约定每个会话中的每位用户各有一条当前待办，`/todo set 买牛奶` 覆盖自己的旧值。完整多条清单见[存储教程](https://alonabot.github.io/docs/tutorial/storage)，需要排序、删除和并发追加时用表记录每条待办，避免读改写同一个 JSON 数组丢更新。

在 `plugin.go` 增加 `net/url` 与 `github.com/AlonaBot/AlonaBot/sdk/kv` 导入。将类型与函数放在包级，参数结构体保留任务正文中的空格。

```go
type todoArgs struct {
	Text string `arg:"text,raw"`
}

func todoKey(c *sdk.CommandContext) string {
	return "todo/" + url.PathEscape(c.Session()) + "/" + url.PathEscape(c.User())
}

func registerTodo(p *sdk.Plugin) {
	group := p.Group("todo")
	group.Command("set").Description("Replace your current task").Handle(func(c *sdk.CommandContext, args todoArgs) error {
		if err := kv.Set(c, todoKey(c), []byte(args.Text)); err != nil {
			return err
		}
		return c.Reply(c.T("saved"))
	})
	group.Command("show").Description("Show your current task").Handle(func(c *sdk.CommandContext) error {
		value, ok, err := kv.Get(c, todoKey(c))
		if err != nil {
			return err
		}
		if !ok {
			return c.Reply(c.T("empty"))
		}
		return c.Reply(string(value))
	})
}
```

在 `New` 调用 `registerTodo(p)`。将 `i18n/en-US.json` 改成 `{"messages":{"saved":"Saved","empty":"No task"}}`，`zh-CN.json` 改成 `{"messages":{"saved":"已保存","empty":"暂无待办"}}`。保存成功而回复失败时，待办已经生效。不要把读取错误显示成“暂无待办”。

用下面的测试替换原 hello 测试，保留模板的 `testing` 和 `plugintest` 导入。

```go
func TestTodoIsolation(t *testing.T) {
	h := plugintest.New(t).Plugin(New()).Start()
	alice := plugintest.User{ID: "alice"}
	room := plugintest.Group("room")
	h.Text(room, alice, "/todo set buy  milk").RequireReply(t, "Saved")
	h.Text(room, alice, "/todo show").RequireReply(t, "buy  milk")
	h.Text(room, plugintest.User{ID: "bob"}, "/todo show").RequireReply(t, "No task")
	h.Text(plugintest.Private(alice.ID), alice, "/todo show").RequireReply(t, "No task")
}
```

执行 `go test ./...`、`alonabot check .`、`alonabot test .`。用同一数据目录重启开发实例，验证同一身份与会话可以读回原文。只在新建的测试数据目录做清空演练。

## 让 Agent 查询静态帮助

用户询问“如何查看待办”时，提供只读帮助工具。将以下代码放到同包文件，导入 `github.com/AlonaBot/AlonaBot/sdk` 与 `github.com/AlonaBot/AlonaBot/sdk/tool`，在 `New` 调用 `registerHelp(p)`。工具返回结构化数据，未知主题由 `Found` 区分。无需读取真实用户的待办。

```go
type helpQuery struct {
	Topic string `json:"topic"`
}

type helpResult struct {
	Found   bool   `json:"found"`
	Command string `json:"command"`
}

func lookupHelp(_ *sdk.ToolContext, q helpQuery) (helpResult, error) {
	if q.Topic == "todo" {
		return helpResult{Found: true, Command: "/todo show"}, nil
	}
	return helpResult{}, nil
}

func registerHelp(p *sdk.Plugin) {
	p.Tool("lookup_help").Description("Look up a command by topic").
		Effect(tool.ReadOnly).Access(tool.AccessAllowlist, "@agent").Handle(lookupHelp)
}
```

核对工具注册及 `{"topic":"todo"}`、未知主题两种返回。涉及修改订阅时另设写工具，声明实际副作用、调用方及用户权限；要求确认的操作只在获准后执行。工具参数中的用户 ID 不能代替调用上下文的真实身份。
