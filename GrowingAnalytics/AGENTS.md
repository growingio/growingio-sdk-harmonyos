# GrowingAnalytics 模块指南

核心分析 SDK（`@growingio/analytics`），公开入口为 `index.ets`。

## 代码入口

- `src/main/ets/components/interfaces/`：公开 API（`GrowingAnalytics`）、配置（`GrowingConfig`）、曝光配置
- `src/main/ets/components/core/`：`AnalyticsCore`、多实例 `Context`、`Session`、`DeviceInfo`、`UserIdentifier`、`Network`、`EventTimer`、`Hybrid`、`Flutter`、`ForceLogin`
- `src/main/ets/components/event/`：事件模型、`EventBuilder`、`EventPersistence`（RDB）、`EventSender`、Protobuf/JSON 编码
- `src/main/ets/components/autotrack/`：无埋点页面（`AutotrackPage`）、点击（`AutotrackClick`）、元素曝光（`ViewImpression`）
- `src/main/ets/components/circle/`、`mobileDebugger/`、`plugins/`、`utils/`：圈选、移动调试、插件接口与并发/加密工具
- `src/test/`：Hypium 单元测试（新增测试文件必须在 `src/test/List.test.ets` 注册）

## 核心设计约束

1. **初始化与开关拦截**：`start()` 前禁止任何采集、RDB 读写或网络行为；新增任何采集路径必须校验 `config.dataCollectionEnabled`，新增设备/环境字段须评估 `ignoreField` 位掩码支持。
2. **异步管道与不重复上报**：序列化/压缩（`@Concurrent`）与 RDB/RCP 网络 IO 均在后台执行；单批上限 500 条 / 2MB；HTTP 2xx/3xx 成功后从 RDB 物理删除，失败保留并走退避重试，由 `isUploading` 防止并发重发。
3. **多 Tracker 隔离**：状态按 `trackerId` / `GrowingContext` 隔离，不将主 Tracker 状态硬编码为全局唯一（注意静态集合对子 Tracker 的遍历与清理）。
4. **公开 API 变更必查**：同步 `index.ets` 导出、`GrowingConfig.copy()`、类型签名、`obfuscation-rules.txt` / `consumer-rules.txt`、`README*.md` 及对应单测。

## 三种模式（NewSaaS / CDP / SaaS）差异速查

修改逻辑前先确认目标模式，严禁把单产品线需求无意扩散到全部模式：

| 维度 | NewSaaS | CDP | SaaS |
| :--- | :--- | :--- | :--- |
| 数据编码 | Protobuf（可降级 JSON）+ Snappy + XOR | 同 NewSaaS | 纯 JSON + Snappy + XOR；点击支持 `mergeSaaSClick` 分组合并 |
| 无埋点路径 | 标准 XPath | CDP/SaaS XPath 格式，携带 `pageShowTimestamp` | 同 CDP |
| 会话附加事件 | `VISIT` / `APP_CLOSED` | 同 NewSaaS | 初始化/刷新 Session 按需补发 `SaaSVisitorEvent`、`FakePageEvent` |
| 专有能力 | 支持 `ViewImpression`（需同时开启 `autotrackEnabled`）与 `ForceLogin` | 不支持曝光采集 | 不支持曝光采集；Hybrid 含 SaaS 脚本注入分支 |

## 单元测试与验证约定

- 测试文件位于 `src/test/<Module>.test.ets`，新增文件后**必须注册到 `src/test/List.test.ets`**。
- 复用 `src/test/doubles/` 与 `src/test/helpers/TestBuilders.ets`；在 `beforeEach` / `afterEach` 中重置 `AnalyticsCore`、`GrowingContext`、`Session._reset()` 等全局静态状态。
- 核心路径变更需按影响面覆盖：Protobuf vs JSON、压缩/加密开关组合、`dataCollectionEnabled = false` 拦截及失败重试；异步链路使用等待钩子或同步执行器，不用固定 `setTimeout` 猜时序。
- 改源码至少运行 `python3 scripts/sdk_verify.py build GrowingAnalytics`；触及事件、存储、网络、Session、用户标识或配置时必须运行 `python3 scripts/sdk_verify.py test`。
