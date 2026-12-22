# 让下一位作者看懂代码

读者通常从一个可见结果开始追代码，例如发送一条回复、保存一次配置或停止一个插件实例。注释要帮助读者回答三个问题：函数保证什么，调用方还要做什么，失败后哪些状态仍然有效。先把名字和函数体写清楚，再补函数体无法表达的契约。

## 先从真实调用路径开始

单独看一条注释很难判断它是否有用。先找到入口、调用方和用户能观察到的结果。

```go
func hello(c *sdk.CommandContext) error {
	return c.Reply(c.T("hello"))
}
```

调用路径已经表达了“读取翻译并回复”。下面的行注释只是复述代码：

```go
// 获取问候语。
text := c.T("hello")

// 发送问候语。
return c.Reply(text)
```

如果失败后有状态已经改变，注释应说明这些结果，并放在声明上：

```go
type noteArgs struct {
	Text string `arg:"text,raw"`
}

// saveNote 保存当前用户的笔记并回复确认。
// 保存先于回复完成，因此返回错误时笔记可能已经生效。
func saveNote(c *sdk.CommandContext, args noteArgs) error {
	if err := kv.Set(c, "note/"+url.PathEscape(c.User()), []byte(args.Text)); err != nil {
		return err
	}
	return c.Reply(c.T("saved"))
}
```

这句话来自函数里的实际顺序。`hello` 没有写入状态，就不要为它编造失败契约。

## 声明注释说明契约

包注释放在 `package` 声明前。导出声明的第一句话以标识符开头。私有函数也要写注释，只要它的名称和签名没有表达完整契约。

```go
// Package feed 读取订阅源并按发布顺序返回文章。
package feed

// NewClient 创建订阅源客户端，请求期限由每次调用的上下文决定。
func NewClient(httpClient *http.Client) *Client {
	return &Client{http: httpClient}
}

// Fetch 按从旧到新的顺序读取文章。
// 调用方根据返回的错误决定是否推进游标。
func (c *Client) Fetch(ctx context.Context, cursor string) ([]Article, error) {
	// ...
	return nil, nil
}

// snapshot 返回配置的副本，调用方可以修改返回值。
func (p *Plugin) snapshot() Config {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.config.Clone()
}
```

`Fetch` 说明了排序和游标责任，`snapshot` 说明了返回值的所有权。实现只复制切片头时，不能把它写成“返回副本”。应补齐复制逻辑，或明确说明共享数据的生命周期。

## 用返回值展示失败后的状态

返回值语义要结合调用方说明。下面的调用方在错误时直接返回，因此它只适用于“错误时没有可用文章”的契约：

```go
articles, err := client.Fetch(ctx, cursor)
if err != nil {
	return fmt.Errorf("fetch articles: %w", err)
}
for _, article := range articles {
	if err := deliver(ctx, article); err != nil {
		return err
	}
}
```

如果实现还会返回部分文章和错误，调用方必须保留这些文章，函数签名也要让新的游标语义可见：

```go
// Fetch 返回从 cursor 之后读取的文章和新的游标。
// 返回错误时，articles 仍是已经成功解析的文章，nextCursor 只覆盖连续成功的范围。
func (c *Client) Fetch(ctx context.Context, cursor string) (articles []Article, nextCursor string, err error) {
	for page := range c.pages(ctx, cursor) {
		batch, pageCursor, err := c.readPage(page)
		if err != nil {
			return articles, nextCursor, fmt.Errorf("read page %q: %w", page, err)
		}
		articles = append(articles, batch...)
		nextCursor = pageCursor
	}
	return articles, nextCursor, nil
}
```

对应的调用方需要先处理已经读到的文章，再决定是否保存 `nextCursor`。注释中的每个保证都应能在实现、调用方或测试中找到依据。

字段注释说明单位、零值和真正影响使用的约束：

```go
type Subscription struct {
	// Cursor 是下一次同步的起点，空值表示首次同步。
	Cursor string

	// Interval 是两次轮询之间的时间，必须为正数。
	Interval time.Duration
}
```

`Title string // 标题` 只重复了字段名，省略即可。

## 用函数示例解释 SDK 入口

面向插件作者的入口，应展示一条最短的完整用法。示例包含初始化、注册、触发和错误处理，读者能看出结果从哪里产生。

```go
package plugin

import "github.com/AlonaBot/AlonaBot/sdk"

// New 创建问候插件，每次调用返回独立的实例。
func New() *sdk.Plugin {
	p := sdk.NewPlugin()
	p.Command("hello").Description("Say hello").Handle(func(c *sdk.CommandContext) error {
		return c.Reply("Hello AlonaBot")
	})
	return p
}
```

代码旁边只解释读者需要作出的选择：

- 命令路径写 `hello`，用户输入时带命令前缀 `/hello`，回复发回当前会话。
- `alonabot run` 从 `New` 生成运行入口。需要自己写 `main` 时调用 `sdk.Run(New())`，返回的错误表示启动失败或连接意外断开。

getter 和一句话已经说清的函数可以省略用法代码。创建插件、注册命令、发送消息、保存状态和停止实例等入口应保留一段完整示例。

## 用行注释解释顺序和原因

行注释只写函数体无法直接表达的顺序、原因或后果。下面的顺序决定了首次同步的用户体验：

```go
// 首次订阅只记录当前最新位置，避免向群里补发历史文章。
if firstSync {
	return saveCursor(ctx, newestID)
}

for _, article := range articles {
	if err := deliver(ctx, article); err != nil {
		return fmt.Errorf("deliver article %q: %w", article.ID, err)
	}
}
```

注释解释了为什么提前返回，没有重复“判断 `firstSync`”或“调用 `saveCursor`”。

复杂流程只标出少数有业务意义的阶段：

```go
// 先验证全部目标，避免只更新前几个目标后才发现配置无效。
if err := validateTargets(targets); err != nil {
	return err
}

// 只推进连续成功的范围，重启后从第一个失败目标重试。
for _, target := range targets {
	if err := updateTarget(ctx, target); err != nil {
		return fmt.Errorf("update target %q: %w", target.ID, err)
	}
}
```

每一次赋值、判错和循环都编号，会让真正重要的顺序信息消失。

## 反例要展示故障结果

反例要包含最小函数和可观察后果，帮助读者判断同类代码是否存在风险。

### 反例：注释承诺了实现没有提供的保证

```go
// snapshot 返回配置的深副本。
func (p *Plugin) snapshot() Config {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.config
}
```

`Config` 含有切片或 map 时，结构体复制只会复制这些字段的引用。调用方修改返回值可能改动缓存。修复应落在实现上：

```go
// snapshot 返回配置的独立副本。
func (p *Plugin) snapshot() Config {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.config.Clone()
}
```

如果确实需要共享视图，应通过类型或 API 设计表达只读语义。把“调用方不得修改”写进普通返回值的注释，约束很容易被忽略。

### 反例：注释描述了旧实现

```go
// 先写入文件，再更新内存配置。
func (f *File) Save(config Config) error {
	f.config = config
	return os.WriteFile(f.path, config.Bytes(), 0o600)
}
```

实际顺序是先更新内存，再写文件。写文件失败后，内存已经变化，原注释会误导排障。若契约要求失败后内存保持原值，应调整实现：

```go
// Save 写入配置文件后更新内存快照。
// 文件写入失败时，内存快照保持不变。
func (f *File) Save(config Config) error {
	if err := os.WriteFile(f.path, config.Bytes(), 0o600); err != nil {
		return fmt.Errorf("write config: %w", err)
	}
	f.config = config
	return nil
}
```

### 反例：行注释遮住了复杂函数

```go
// 处理文章。
func process(article Article) error {
	// 检查标题。
	if article.Title == "" {
		return errors.New("missing article title")
	}
	// 保存文章。
	return store.Save(article)
}
```

这些注释没有说明保存的目的、重复文章的行为或错误后的状态。可以先给函数命名，再为确实存在的业务契约补声明注释：

```go
// storeArticle 保存可投递文章。
func storeArticle(article Article) error {
	if article.Title == "" {
		return errors.New("missing article title")
	}
	return store.Save(article)
}
```

只有在 `Save` 的实现或测试确认重复 ID 的行为后，才把这项行为写入注释。

## 并发、取消和清理要写出责任边界

并发安全和资源所有权很少能从短函数名看出来。注释只写调用方必须知道的责任：

```go
// Run 启动轮询并阻塞到 ctx 取消或任务失败。
// 返回前等待当前请求结束。
func (p *Plugin) Run(ctx context.Context) error {
	// ...
	return nil
}

// updateCache 在调用期间持有写锁。
// loader 只读取外部数据，不访问 p.cache。
func (p *Plugin) updateCache(loader func() (Config, error)) error {
	// ...
	return nil
}
```

“线程安全”“支持优雅退出”这类概括词无法帮助调用方做决定。应说明锁的范围、资源关闭时机、取消后的状态或回调限制，并且每句话都要有实现依据。

## 交付前检查注释是否仍然正确

修改函数时同时检查注释、所有调用方和失败路径：

1. 返回值是否仍按注释描述排序、部分成功和所有权。
2. 调用方是否仍承担注释写明的提交、关闭、重试或取消责任。
3. 早返回、上下文取消和清理路径是否产生了注释没有提到的状态。
4. 导出入口是否有一段能说明输入、调用和可见结果的完整示例。
5. 注释是否只解释函数体无法表达的契约，删除逐行复述代码的句子。

真正有用的注释能让读者少追一个调用方，或避免一次会丢数据、重复发送、泄漏资源的修改。若注释无法支持这样的判断，优先改名字、函数结构或测试，再决定是否保留注释。
