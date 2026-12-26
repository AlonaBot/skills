# 配置与存储

> AlonaBot 0.7.0 · 最后更新 2026-12-26

## 配置

插件与 Agent 使用 `plugin_config_schema.json`，Adapter 使用 `adapter_config_schema.json`，与 `plugin.yaml` 同目录：

```json
{
  "greeting": {"type": "string", "description": "Greeting", "default": "Hello", "profile": true},
  "enabled": {"type": "bool", "default": true},
  "token": {"type": "string", "description": "Access token", "secret": true}
}
```

配置按字段声明，无版本号与迁移列表。需要改名搬移旧值时，用 `p.OnConfigLoad(func(ctx context.Context, raw json.RawMessage) (json.RawMessage, error))` 做可重复的纯变换，保留未知键。SDK 随后补值、无损转换和校正，required 仍缺失时准备失败；同代次 RESUME 要求完整结果与原快照一致。

从 OnStart 开始读取 `p.Config()`；Handler 用 `c.Config()` 取得本次调用冻结的会话配置视图。`p.Sub(id).Config()` 读取 Schema 中同名 object 的基础配置。getter 与声明类型一致：

| 类型 | 方法 |
| --- | --- |
| string/text | `String(key)` |
| int/float/bool | `Int(key)`（int64）、`Float(key)`（float64）、`Bool(key)` |
| 无 items 的 list | `Strings(key)` |
| object / 对象 list | `Object(key)` / `Objects(key)` |
| dict | `Dict(key)`，值为 `json.RawMessage` |
| template/template_list | `Template(key)` / `TemplateList(key)`，`Key()` 取得选中模板 |

`profile: true` 允许会话配置文件覆盖字段。优先标记 Handler 使用的叶字段；启动连接、token 与后台缓存取基础配置。复合覆盖字段的整棵子树须无 secret。读取未声明键或类型不匹配的方法会 panic。

secret 仅用于 string/text，省略 default 与 options。Config 返回明文，空串表示未设置；业务数据、日志与错误省略凭证。配置翻译放 `i18n/<locale>.json` 的 `config`，用户回复放 `messages`，至少提供 en-US；`c.T(key, name, value, ...)` 取回复文案。命令英文说明写 `.Description(...)`，其他语言通过顶层 `commands` 按完整命令路径覆盖。

运行时选项源、模板、配置示例图片按需读取[配置教程](https://alonabot.github.io/docs/tutorial/config)。修改后运行 `alonabot check`，构建工具自动嵌入资源。

### 善用高阶 Schema 声明

写超过几个配置项或存在开关、模式切换、多态条目、模型选择或长文本时，先速查锁定 SDK 的 `contracts/configschema/declaration.go`（`go list -m -f '{{.Dir}}' github.com/AlonaBot/AlonaBot`），优先用原生声明而不是把所有字段平铺出来：

- **`condition`**：声明依赖同级字段值的显示条件（如 `"condition": {"mode": "webhook"}`）。不满足条件时 WebUI 自动隐藏，且 Core 仅在满足条件时校验 `required`，避免无关字段阻塞保存。
- **`options_from`**：从运行时服务拉取动态下拉选项（如选择 Agent 模型配置 `@agent/ai.models`），比手填字符串更不易出错。
- **`template` / `template_list`、`slider`、`editor_mode` + `editor_language`、`obvious_hint`、`invisible`**：分别用于多态配置项、有界数值滑块、带语法高亮的代码/文本编辑框、醒目提示和内部过渡字段。

## 热更新

字段声明 `"reload":"hot"` 并在根插件登记 `p.OnConfigChanged(func(ctx context.Context, change config.Change) error)`。`change` 提供 `Old`、`New`、`ChangedPaths`、前后修订；回调从 `change.New` 构建运行态，报错时保留旧运行态，成功后 SDK 发布快照。在途调用保留冻结视图，修订号见 `change.PreviousRevision` 和 `change.Revision`。

缺省为 restart；所有变化均为 hot 才执行一次热回调，混合变化通过重启共同生效。保存与应用分开；管理客户端保存时携带读取到的代次与修订，应用及结果核对沿用同一 `operation_id`，陈旧基线返回 409。显式 reload 保留候选代次流程。

## KV 与 SQLite

简单状态使用 `sdk/kv`：

```go
if err := kv.Set(c, "subscription/topic", []byte(topic)); err != nil {
	return err
}
value, ok, err := kv.Get(c, "subscription/topic")
```

上面分别展示写和读，实际保存后无需立即回读。工程里把这些调用写成 `internal/store` 的函数，键名只在那里出现。先处理读取错误，再判断存在性。`Get` 的 ok 表示键存在；`Delete` 删除，`List` 按前缀分页。KV 存入受管 SQLite，与业务数据一起按代次复制和回退。

需要 SQL 时使用 `sqlitedb.Open(ctx)`，需要 ORM 时使用 `gormdb.Open(ctx)`，两者共享受管连接。迁移在 New 中二选一登记：`sqlitedb.Migrate(p, fn)` 或 `sqlitedb.Migrations(p, list)`；GORM 使用对应包入口。版本化 Migration 的 ID 非零、唯一且递增，Up 使用传入事务，已发布 ID 保持原含义。

reload/update 使用独立候选数据库，准备失败保留旧数据；同代次 RESUME 复用数据库并跳过迁移回调。框架外数据库由插件管理，准备期间写外部数据时声明 `prepare_effects: external`。

## 插件文件

在就绪的 Handler 中通过 `component.DataDir(c)`（`sdk/component`）取得插件数据目录，跨 restart 保留；更新回退保持文件现状。需要随代次回退的数据放 KV 或受管 SQLite。传入就绪的上下文，缺少它会 panic。随包只读资源用 `component.PackageDir(c)`，无资源时先检查路径是否为空。

## 例子：每次命令读取当前问候语

先只保留上面 Schema 的 `greeting` 字段。在模板 `New` 返回前登记命令，使用会话视图，避免在构造时缓存全局值。

```go
p.Command("greet").Description("Show the configured greeting").Handle(func(c *sdk.CommandContext) error {
	return c.Reply(c.Config().String("greeting"))
})
```

在模板测试文件加入以下用例。会话覆盖另用两个不同配置的会话验证，确认基础值未被改写。

```go
func TestGreeting(t *testing.T) {
	p := New()
	h := plugintest.New(t).Plugin(p).Config(p, `{"greeting":"Hi"}`).Start()
	h.Text(plugintest.Private("alice"), plugintest.User{ID: "alice"}, "/greet").RequireReply(t, "Hi")
}
```

若只改了 Schema，`check` 成功后仍要跑 `alonabot test .`。例如声明 hot 却缺回调会在激活时报 `hot config fields require OnConfigChanged`。没有在线更新需求就保留默认重启行为。旧字段 `welcome` 改名时，只在缺少 `greeting` 且存在旧键时复制值，再删除已迁移的旧键。用已有新值、只有旧值和重复加载检查迁移，持久化升级见[配置](https://alonabot.github.io/docs/advanced/config)与[存储](https://alonabot.github.io/docs/tutorial/storage)。
