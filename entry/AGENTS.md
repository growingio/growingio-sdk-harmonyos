# Entry 示例应用指南

`entry` 是 SDK 综合接入示例（非发布产物），账号与数据源配置均使用占位符，严禁写入真实凭据或签名密钥。

## 代码入口

- `src/main/ets/entryabilitystage/EntryAbilityStage.ets`：SDK 配置与启动
- `src/main/ets/entryability/EntryAbility.ets`：URL Scheme 与窗口生命周期接入
- `src/main/ets/pages/`：埋点、计时器、子 Tracker、Hybrid、通用属性等示例页

## 修改约束

1. 保持通过 SDK 公开 API 与标准生命周期接口接入，不绕过隐私同意或篡改 SDK 内部状态。
2. 演示 NewSaaS / SaaS / CDP 差异时明确标注适用模式，不混用配置。
3. 新增公开 API 时按需补充示例页，不提交本地临时调试配置。

## 验证

- 修改本模块运行 `python3 scripts/sdk_verify.py build entry`；若联动修改了 SDK 源码，同时验证对应 HAR 构建与单测。
