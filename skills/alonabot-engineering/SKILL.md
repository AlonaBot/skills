---
name: alonabot-engineering
description: 设计、开发或审查 AlonaBot 组件（plugin、adapter、agent、webui）代码时使用，处理职责划分、分包、原生特性与解耦取舍、注释、多层次测试、Git 分支、提交、PR、Changelog 与版本维护。
compatibility: AlonaBot 0.7.0；Go 1.27.1+（WebUI 另按 package.json 选择 Node 工具链）。
metadata:
  alonabot-version: "0.7.0"
  updated: "2026-12-26"
---

# 让组件容易读懂和修改

> AlonaBot 0.7.0 · 最后更新 2026-12-26

收到需求后，先说清用户做什么、能看到什么结果、失败后哪些状态仍然有效。读当前 diff、仓库约定、入口、调用方和已有测试。开发 plugin / agent / webui 同时使用 `alonabot-plugin`，对接平台使用 `alonabot-adapter`。已有项目沿用明确约定，新 Go 工程默认遵循 [Google Go Style Guide](https://google.github.io/styleguide/go/guide)、[Decisions](https://google.github.io/styleguide/go/decisions) 和 [Best Practices](https://google.github.io/styleguide/go/best-practices)，WebUI 前端沿用项目既有的 TypeScript / React / Lint 规范。以下是 AlonaBot 场景下的应用建议。

## 按任务选读

- 新建组件、增加功能、保存数据或拆分代码前，读[职责划分与分包](references/design.md)。开始保存数据或出现第二个功能时，就按功能分包并分出 `internal/store`。
- 出现第二种实现、步骤开始增减，或一处改动牵连多个文件时，读[按变化选择解耦办法](references/patterns.md)。变化还没发生时写最直接的代码。
- 写注释或交接时读[让读者看懂契约](references/comments.md)。用简体中文写新项目注释，既有仓库沿用原语言。
- 处理网络、持久化、并发及失败时读[资源与错误](references/runtime.md)。先确认谁启动、谁停止、谁能决定是否重试。
- 开发和审查时读[测试与审查](references/testing.md)。选择能发现真实回归的最短验证路径。
- 初始化 Git、提交、发 PR 或维护发行版时读[协作与版本](references/maintenance.md)。按用户授权推进，写代码、提交、推送、开 PR、合并和发布分别核对范围。

## 贯穿示例：给订阅增加关键词过滤

用户希望每个会话只收到自己感兴趣的文章。先确定未配置时仍推送全部、匹配范围是标题还是全文，以及旧订阅如何读取。若约定只匹配标题，在 `store` 的订阅结构增加关键词，由订阅功能的业务文件在抓取后按订阅过滤，共用的源缓存仍保存所有文章。直接过滤共享缓存会让第二个会话漏收。

先从两条同源订阅走一遍，确认 A 的过滤不会影响 B。若游标表示已检查的位置，未匹配的文章也推进游标；若表示投递成功，须另行处理跳过记录。失败后的重放行为取决于原契约。同步配置说明、默认行为、升级影响及必要测试。无需为一个标题判断引入过滤器框架。

交接时给出实际使用示例、改动位置、验证结果和仍存在的风险。审查发现按影响排序，注明文件位置、触发条件和可验证的修复方式。
