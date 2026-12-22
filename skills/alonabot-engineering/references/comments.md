# 让下一位作者看懂代码

读者通常从一个可见结果开始追代码，例如“发送一条回复”“保存一次配置”或“停止一个插件实例”。注释要帮助读者回答三个问题：函数保证什么，调用方还要做什么，失败后哪些状态仍然有效。先把名字和函数体写清楚，再补函数体无法表达的契约。

## 先从真实调用路径开始

单独看一条注释很难判断它是否有用。先找到入口、调用方和用户能观察到的结果。

```go
func (p *Plugin) HandleHello(ctx context.Context, event MessageEvent) error {
	text := p.i18n.Text(event.Locale, "hello")
	return event.Session.Reply(ctx, text)
}
```

调用路径已经表达了“读取翻译并回复”。下面的行注释没有增加信息，应删除：

```go
// 获取问候语。
text := p.i18n.Text(event.Locale, "hello")

// 发送问候语。
return event.Session.Reply(ctx, text)
```

调用方真正需要知道的是回复失败后发生了什么，注释应放在声明上：

```go
// HandleHello 回复当前会话的本地化问候语。
// 回复失败时不记录已发送状态，调用方可以安全地按原事件重试。
func (p *Plugin) HandleHello(ctx context.Context, event MessageEvent) error {
	text := p.i18n.Text(event.Locale, "hello")
	return event.Session.Reply(ctx, text)
}
```

注释说明了调用后的行为，函数体保留了动作本身。这里不需要解释 `Text` 或 `Reply` 的名称已经表达的内容。

## 声明注释说明契约

包注释放在 `package` 声明前。导出声明的第一句话以标识符开头。私有函数也要写注释，只要它的名称和签名没有表达完整契约。

```go
// Package plugin 将订阅源中的新文章推送到已授权的会话。
package plugin

// New 创建一个独立的插件实例。
// 每个实例拥有自己的客户端和停止句柄，停止一个实例不会影响其他实例。
func New(client *Client) *Plugin {
	return &Plugin{client: client}
}

// Fetch 按从旧到新的顺序读取文章。
// 网络失败时返回已经读取的文章和错误，调用方根据投递结果决定是否推进游标。
func (c *Client) Fetch(ctx context.Context, cursor string) ([]Article, error) {
	// ...
	return nil, nil
}

// snapshot 返回配置的独立副本。
// 调用方可以修改返回值，修改不会影响缓存中的配置。
func (p *Plugin) snapshot() Config {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.config.Clone()
}
```

`Fetch` 的注释交代了排序、部分结果和游标责任。`snapshot` 的注释交代了返回值所有权。若实现只复制切片头，底层数组仍然共享，注释不能写成“独立副本”，应修正实现或明确共享范围。

## 注释要跟随返回值和所有权

返回值的语义通常比参数名称更需要说明。看下面的调用方：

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

如果 `Fetch` 失败时仍可能返回文章，调用方就会丢失这些文章。函数契约必须与调用方一致，或者调用方必须处理部分结果。一个明确的实现可以这样写：

```go
// Fetch 返回从 cursor 之后读取的文章和新的游标。
// 返回错误时，articles 仍然是已成功解析的文章，nextCursor 只覆盖连续成功的范围。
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

字段注释也要说明单位、零值和所有权。下面的信息足够支持调用方做决定：

```go
type Subscription struct {
	// Cursor 是下一次同步的起点，空值表示首次同步。
	Cursor string

	// Interval 是两次轮询之间的时间，必须为正数。
	Interval time.Duration
}
```

`Title string // 标题` 只重复了类型和字段名，读者从声明已经知道这些信息。

## 用函数示例解释 SDK 入口

面向插件作者的入口，应该展示最短的完整用法。示例包含初始化、注册、触发和错误处理，读者复制后能看懂结果从哪里来。

```go
func main() {
	plugin := alonabot.NewPlugin("example")
	plugin.Command("/hello", func(ctx context.Context, call alonabot.CommandCall) error {
		return call.Reply(ctx, "Hello AlonaBot")
	})

	if err := plugin.Run(context.Background()); err != nil {
		log.Fatal(err)
	}
}
```

代码旁边只解释读者需要作出的选择：

- `/hello` 是用户输入的命令，回复通过当前调用的会话发送。
- `Run` 持有插件进程的生命周期，返回错误表示进程无法继续服务。
- 退出时由 `Run` 负责关闭已登记的资源。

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

注释解释了为什么提前返回。它没有重复“判断 `firstSync`”或“调用 `saveCursor`”。

复杂流程可以标出少数有业务意义的阶段：

```go
// 先验证全部目标，避免只更新前几个目标后才发现配置无效。
if err := validateTargets(targets); err != nil {
	return err
}

// 只推进连续成功的范围，重启后会从第一个失败目标重试。
for _, target := range targets {
	if err := updateTarget(ctx, target); err != nil {
		return fmt.Errorf("update target %q: %w", target.ID, err)
	}
}
```

每一次赋值、判错和循环都编号，会让真正重要的顺序信息消失。

## 反例要展示故障结果

只写“不要这样”无法帮助读者识别风险。反例要带上最小函数和可观察后果。

### 反例：注释承诺了实现没有提供的保证

```go
// snapshot 返回配置的深副本。
func (p *Plugin) snapshot() Config {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.config
}
```

如果 `Config` 含有切片或 map，调用方修改返回值仍可能改动缓存。修复方式是复制嵌套数据，或把注释改成真实的共享契约：

```go
// snapshot 返回当前配置的只读视图，调用方不得修改其中的切片和 map。
func (p *Plugin) snapshot() Config {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.config
}
```

公共 API 更适合返回独立副本，因为所有权更容易被调用方正确使用。

### 反例：注释描述了旧实现

```go
// 先写入文件，再更新内存配置。
func (f *File) Save(config Config) error {
	f.config = config
	return os.WriteFile(f.path, config.Bytes(), 0o600)
}
```

实际顺序是先更新内存，再写文件。写文件失败后，内存已经变化，原注释会误导排障。注释应改为真实后果，或者先调整实现：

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

这些注释没有告诉读者保存的目的、重复文章的行为或错误后的状态。可以先给函数和关键分支命名，再补真实契约：

```go
// storeArticle 保存可投递文章。重复 ID 保持已有文章不变。
func storeArticle(article Article) error {
	if article.Title == "" {
		return errors.New("missing article title")
	}
	return store.Save(article)
}
```

如果“重复 ID 保持不变”无法从 `Save` 的实现确认，就不要写进注释，应先检查调用方、存储实现和测试。

## 并发、取消和清理要写出责任边界

并发安全和资源所有权很少能从短函数名看出来。注释要说明谁持锁、谁关闭资源、取消后是否完成清理。

```go
// Run 启动轮询并阻塞到 ctx 取消或任务失败。
// 返回前会等待当前请求结束并关闭 HTTP 响应体。
// 调用方负责取消 ctx，不应再次调用 Run。
func (p *Plugin) Run(ctx context.Context) error {
	// ...
	return nil
}

// updateCache 在调用期间持有写锁，调用方不需要额外加锁。
// loader 不得访问 p.cache，避免在锁内重入。
func (p *Plugin) updateCache(loader func() (Config, error)) error {
	// ...
	return nil
}
```

如果取消会留下未提交的游标或未关闭的进程，也要写清楚这些结果。不要用“线程安全”“支持优雅退出”这类无法验证的概括词替代具体契约。

## 交付前检查注释是否仍然正确

修改函数时同时检查注释、所有调用方和失败路径：

1. 返回值是否仍按注释描述排序、部分成功和所有权。
2. 调用方是否仍承担注释写明的提交、关闭、重试或取消责任。
3. 早返回、上下文取消和清理路径是否产生了注释没有提到的状态。
4. 导出入口是否有一段能说明输入、调用和可见结果的完整示例。
5. 注释是否只解释函数体无法表达的契约，删除逐行复述代码的句子。

真正有用的注释通常能让读者少追一个调用方，或避免一次会丢数据、重复发送、泄漏资源的修改。若注释不能支持这样的判断，优先改名字、函数结构或测试，再决定是否保留注释。
