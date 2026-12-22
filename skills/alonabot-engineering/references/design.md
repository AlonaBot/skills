# 从一条调用路径决定结构

读者从 `New` 找到 `/hello` 后，应能直接看到它回复了什么。一个命令可在 `plugin.go` 直接注册，测试放 `plugin_test.go`。配置文件、翻译和清单按模板保留。跟着真实的变化拆分，目录数量没有目标值。

| 发生的变化 | 推荐做法 | 常见反例 |
| --- | --- | --- |
| 新增第二个问候命令 | 复用同一个格式化函数，文案交给 i18n | 为两条命令各建 Controller、Service、Repository |
| 订阅管理和定时推送同时增长 | `commands.go` 管输入，`subscription.go` 管订阅，`delivery.go` 管投递 | `manager.go` 集中所有操作，再套一层转发 |
| 同一平台多账号 | `instance` 持有客户端、账号与停止逻辑 | 全局 `currentAccount` 让后启动的账号覆盖前者 |
| 两个调用方的权限不同 | 保留两处权限检查，共享获准之后的业务操作 | 为消除三行重复，把管理员检查移到可跳过的参数里 |
| 一段解析逻辑有独立输入输出且被多处使用 | 先提取同包函数，依赖边界稳定后再建包 | 按文件行数拆包，产生循环依赖后引入全局注册表 |

## 先看调用处

反例让读者追踪三个构造函数，才能发现实际只做子串匹配。

```go
return NewFilterManager(NewTitleStrategy(keyword)).Execute(article)
```

若单处使用，直接写 `strings.Contains(article.Title, keyword)`。若多个入口共用“任一关键词命中，空列表全部通过”的约定，给这个行为命名。

```go
func matchesTitle(title string, keywords []string) bool {
	for _, word := range keywords {
		if strings.Contains(title, word) {
			return true
		}
	}
	return len(keywords) == 0
}
```

这里区分大小写。若空关键词非法，在接收配置时拒绝它，否则空字符串会匹配所有标题。修改匹配规则时只需要读这个函数与配置入口。

## 什么时候引入接口

下载后解析 RSS 时，`parseFeed(r io.Reader)` 让 HTTP 响应体和 `strings.NewReader` 共用解析逻辑，响应体仍由打开它的调用方关闭。反例是先定义带下载、解析、持久化和推送四个方法的 `FeedService`，测试解析时还要伪造另外三个方法。只使用一个具体客户端且没有替换需求时，直接传具体类型。确有多种实现时，在消费方定义其需要的最小方法集。

## 依赖与兼容

先核对 SDK、标准库和现有依赖。固定间隔任务先看 SDK 调度，简单 XML 用 `encoding/xml`。若需要兼容多种订阅格式，说明现有方案缺口、候选库维护成本和替代方案，按项目授权添加。核对 `go.mod`、`go.sum` 的实际变化，避免顺带升级整个依赖树。运行 `gofmt`，按工程现有配置执行静态检查。改内部签名同步调用方；已发布命令、配置键、存储格式和平台动作先考虑老用户如何升级。
