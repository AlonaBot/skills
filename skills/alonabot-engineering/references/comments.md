# 让读者看懂契约

注释回答三个问题：它保证什么，调用方要遵守什么，失败后哪些状态仍然有效。先把名字和函数体写清楚，再补代码表达不了的内容。每句话都要能在实现、调用方或测试里找到依据。

## 哪些地方要写

| 位置 | 写什么 | 可以省略 |
| --- | --- | --- |
| 包 | `Package x` 开头，说明做什么、不负责什么，整个包只写一处 | 作者、日期 |
| 导出声明 | 以标识符开头的完整句子，说明职责和约束 | 无 |
| 私有函数 | 名称和签名看不出的顺序、所有权、并发要求和错误含义 | 职责清楚的简单函数 |
| 字段 | 单位、零值含义、由哪把锁保护 | 只重复字段名的说明 |
| 函数体 | 阶段目的，以及某个判断或顺序的原因 | 赋值、判错和返回 |

注释只写代码现在的行为。未完成的能力写“尚不支持 X”，不写计划和任务编号。

## 参数写进句子

反例：清单逐项翻译了签名，却没说明频道为空时怎么办，也没说明失败后的状态。

```go
// PauseAll 暂停全部订阅。
//
// 参数：
//   - ctx：上下文。
//   - session：会话。
//   - channel：频道。
//
// 返回：错误。
func PauseAll(ctx context.Context, session, channel string) error
```

改成句子，只写调用方需要知道的内容。

```go
// PauseAll 暂停 channel 的全部订阅，channel 为空时改为暂停 session 自己的订阅。
// 逐条保存，中途失败时返回错误，此前的订阅保持暂停。
func PauseAll(ctx context.Context, session, channel string) error
```

## 阶段用编号，细节留给代码

反例：每行都有注释，读完仍不知道为什么先保存后发送。

```go
// 获取文章。
articles, err := fetch(ctx, source)
// 判断错误。
if err != nil {
	return err
}
// 保存文章。
if err := store.SaveArticles(ctx, articles); err != nil {
	return err
}
```

函数有几个明确阶段时，用 `// 1.`、`// 2.` 写出每段做成什么，再补充顺序的原因。只读编号就能复述流程。

```go
// refresh 抓取 source 的文章，保存后把首次出现的部分排队推送。
// 返回错误时没有写入任何内容，下次刷新会重新抓取。
func refresh(ctx context.Context, source Source) error {
	// 1. 抓取并解析文章，此时还没有写入。
	articles, err := fetch(ctx, source)
	if err != nil {
		return fmt.Errorf("fetch %q: %w", source.Name, err)
	}

	// 2. 决定是否推送。首次订阅只记录已有文章，避免向群里补发历史内容。
	queue := !source.FirstSync

	// 3. 在同一个事务里保存和排队，避免文章已记录却没有进入推送队列。
	return store.SaveArticles(ctx, source.ID, articles, queue)
}
```

只有一两步的函数不编号。编号需要嵌套时，先考虑拆出函数。

## 注释不能替代实现

反例：注释承诺了副本，结构体复制却仍共享 `Feeds` 的底层数组，调用方修改返回值会改掉插件的配置。

```go
// snapshot 返回配置的独立副本。
func (s *Settings) snapshot() Config {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.config
}
```

让实现兑现这句话。

```go
// snapshot 返回配置的独立副本，调用方可以修改。
func (s *Settings) snapshot() Config {
	s.mu.RLock()
	defer s.mu.RUnlock()

	config := s.config
	config.Feeds = slices.Clone(config.Feeds)
	return config
}
```

“线程安全”“幂等”“可重试”同样要先核对实现，再写清具体范围，例如“可并发调用，同一订阅的推送按顺序执行”。

## 改代码时一起改注释

反例：实现改成先发送后保存，注释还是旧顺序。排查重复推送的人会先排除真正的原因。

```go
// push 先保存进度再发送，中断时可能漏发一条。
func push(ctx context.Context, session string, article Article) error {
	if err := send.SendText(ctx, session, article.Title); err != nil {
		return err
	}
	return store.SaveProgress(ctx, session, article.ID)
}
```

这里正确的说明是“先发送再保存进度，保存失败时下次会重复发送”。修改函数后核对注释里的顺序、返回值、部分成功和所有权，再核对依赖这些说法的调用方。

## 公开给别人用的入口

RPC 声明、平台动作等供其他组件导入的入口，在注释里附一段最短用法，用 `//` 加一个 Tab 缩进，并确认它能编译。getter 和一句话已经说清的函数省略用法。

```go
// Lookup 按主题查询命令，主题未知时 Found 为 false。
//
//	answer, err := help.Lookup.Call(c, help.Query{Topic: "todo"})
var Lookup = rpc.JSON[Query, Answer]("alonabot-plugin-todo/lookup")
```
