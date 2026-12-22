# GrowingIO HarmonyOS SDK

面向 HarmonyOS（Stage 模型，API 12 ~ API 26）的数据采集分析 SDK，采用 ArkTS 编写，基于 `hvigor` 构建与 `OHPM` 发布。

## 模块结构

- **GrowingAnalytics** (`@growingio/analytics`)：核心采集 SDK（HAR，`byteCodeHar: true`，唯一公开入口 `index.ets`）
- **GrowingToolsKit** (`@growingio/tools`)：开发者调试与圈选工具插件（HAR，公开入口 `Index.ets`）
- **GrowingAnalyticsAtomicService**：元服务适配模块
- **entry** / **entry_wearable**：手机与穿戴设备接入示例应用

各子模块详细约束见对应目录下的 `AGENTS.md`；具体实现直接以 `.ets` 源码与 `src/test/` 单测为准。

## 构建与验证命令

优先使用静默验证脚本（自动裁剪 `hvigor` 冗余日志并校验 Hypium 真实断言结果，避免 `BUILD SUCCESSFUL` 掩盖单测失败）：

```bash
python3 scripts/sdk_verify.py build GrowingAnalytics   # 构建指定模块：GrowingAnalytics | GrowingToolsKit | entry | all
python3 scripts/sdk_verify.py test                     # 运行 GrowingAnalytics Hypium 单测并解析真实通过/失败数
python3 scripts/sdk_verify.py all                      # 全量构建 + 单测 + 混淆规则检查
python3 scripts/check_obfuscation_rules.py             # 检查公开 API 与 obfuscation-rules.txt 同步状态
```

## 全局红线与交付自查

- **ArkTS 严格模式**：禁止 `any`/`unknown`、无类型对象字面量、解构赋值、动态属性访问（语法细节见 `growingio-arkts-coding-style` skill）。
- **零宿主干扰**：`GrowingAnalytics.start()` 前零采集/零存储/零网络；所有数据库与网络 IO 放入 `TaskPool` / `Worker`（主线程零阻塞）；外部调用与系统回调必须 `try-catch` 兜底，严禁向宿主抛出未捕获异常。
- **最小权限与导出边界**：仅使用 `INTERNET` 与 `GET_NETWORK_INFO` 权限；内部实现严禁泄露到模块根 `index.ets` / `Index.ets`，公开符号变更必须同步 `obfuscation-rules.txt`。
- **隐私与数据协议**：所有采集路径受 `dataCollectionEnabled` 开关控制；事件字段命名与类型须同 Android / iOS SDK 及 Protobuf Schema 保持一致。
