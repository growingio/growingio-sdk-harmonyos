# GrowingToolsKit 模块指南

开发者工具模块（`@growingio/tools`），公开入口为 `Index.ets`。

## 代码入口

- `src/main/ets/components/interfaces/GrowingToolsKit.ets`：插件入口与生命周期
- `src/main/ets/components/core/`：导航与 Tracker 信息读取
- `src/main/ets/components/event/`、`network/`：调试事件与网络请求持久化
- `src/main/ets/components/pages/`、`views/`、`utils/`：调试面板 UI、悬浮窗与工具类

## 修改约束

1. 通过 GrowingAnalytics 的 `config.plugins` 接入并由宿主 SDK 驱动生命周期，不增加平行的手动初始化流程。
2. 默认仅在调试环境生效；发布模式启用必须显式通过 `useInRelease`，不得改变默认行为。
3. 调试数据使用独立存储，严禁直接修改 GrowingAnalytics 的事件数据库或上报队列。
4. 悬浮入口与页面导航遵循 UIAbility / WindowStage 生命周期，注意资源释放与深浅色模式兼容。
5. 公开 API 或插件契约变化时，同步 `Index.ets`、`obfuscation-rules.txt`、示例与测试；与 GrowingAnalytics 共享模型时校验协议兼容性。

## 验证

- 修改本模块运行 `python3 scripts/sdk_verify.py build GrowingToolsKit`；涉及插件联动时一并验证 `GrowingAnalytics` 与 `entry`。
