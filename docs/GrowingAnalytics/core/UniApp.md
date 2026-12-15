# UniApp（跨平台应用 / UniMP 桥接）逻辑详解

> **模块归属**: 核心模块 (core)  
> **源文件**: `GrowingAnalytics/src/main/ets/components/core/UniApp.ets`  

本文档描述 GrowingIO HarmonyOS SDK 中 `UniApp` 模块（对外导出为 `GrowingUniAppPlugin`）的设计与实现。该模块提供两套能力：

1. **UniMP 小程序桥接（`configure` / `onUniMPEvent`）**：接收 UniApp / UniMP 小程序通过宿主原生事件通道转发的 5 类事件与 3 类身份同步指令。
2. **旧版页面上报（`trackUniAppPage`）**：保留向后兼容，用于仅需上报 UniApp 页面浏览事件的存量接入。

## 目录

- [概述](#概述)
- [核心架构](#核心架构)
- [UniMP 桥接机制](#unimp-桥接机制)
- [旧版页面事件处理](#旧版页面事件处理)
- [事件场景标记](#事件场景标记)
- [公共 API 接口](#公共-api-接口)
- [使用示例](#使用示例)
- [注意事项](#注意事项)

---

## 概述

当宿主 HarmonyOS 应用集成 UniMP 小程序（或 UniApp 跨平台页面）时，小程序侧产生的埋点与无埋点事件通过宿主回调透传到 `GrowingUniAppPlugin`，由原生 SDK 统一补齐设备/会话/用户上下文并落盘上报。

### 功能特性

| 功能 | UniMP 桥接 (`onUniMPEvent`) | 旧版接口 (`trackUniAppPage`) |
|------|-----------------------------|------------------------------|
| 支持模式 | `NewSaaS`、`CDP` | 仅 `NewSaaS` |
| 白名单与身份权限控制 | ✅ `configure` 显式授权（默认全拒绝） | ❌ 无 |
| 页面浏览 (`PAGE`) | ✅ 支持（含 `query`、`title`、`referralPage`、`protocolType`、`attributes`） | ✅ 支持（仅 `path`、`attributes`） |
| 自定义事件 (`CUSTOM`) | ✅ 支持（含 `path`、`query`、`referralPage`、`attributes`，支持无页面 `onLaunch` 上报） | ❌ 不支持 |
| 元素点击 (`VIEW_CLICK`) | ✅ 支持（含 `xpath`、`xcontent`、`textValue`、`index`、`hyperlink`、`attributes`） | ❌ 不支持 |
| 元素输入变化 (`VIEW_CHANGE`) | ✅ 支持（含 `xpath`、`xcontent`、`textValue`、`attributes`） | ❌ 不支持 |
| 登录用户属性 (`LOGIN_USER_ATTRIBUTES`) | ✅ 支持（需授权 `allowIdentityWrite: true`） | ❌ 不支持 |
| 用户身份同步 | ✅ 支持 `setNativeUserId` / `setNativeUserIdAndUserKey` / `clearNativeUserId`（需授权 `allowIdentityWrite: true`） | ❌ 不支持 |
| 强制 `domain` 覆写 | ✅ 统一覆写为白名单可信 `appId` | 沿用宿主 `AppInfo.domain` |

### 与 Flutter / Hybrid 的区别

| 特性 | UniApp (`onUniMPEvent`) | Flutter | Hybrid |
|------|-------------------------|---------|--------|
| 支持模式 | `NewSaaS` / `CDP` | `NewSaaS` / `CDP` | `NewSaaS` / `CDP` / `SaaS` |
| 页面事件 | ✅ | ✅ | ✅ |
| 点击 / 变化事件 | ✅ | ✅ | ✅ |
| 身份同步 | ✅（按 `appId` 授权） | ✅ | ✅ |
| 圈选支持 | ❌ | ✅ | ✅ |

---

## 核心架构

### 模块组成

- **`UniApp`（导出名 `GrowingUniAppPlugin`）**：
  - `configure(permissions)`：维护 `appId -> allowIdentityWrite` 白名单快照（防御性拷贝，`null` 清空）。
  - `onUniMPEvent(appId, event, data)`：UniMP 桥接统一入口，完成事件名过滤、白名单与模式门禁、信封解析、身份同步与事件分发。
  - `trackUniAppPage(path, attributes)`：旧版单页面事件上报入口。
- **内部桥接事件类**（封装在 `UniApp.ets` 内，不耦合 `Hybrid` 模块）：
  - `UniMPBridgePageEvent`
  - `UniMPBridgeCustomEvent`
  - `UniMPBridgeViewElementEvent`
  - `UniMPBridgeLoginUserAttributesEvent`
- **旧版页面事件类**（`event/uniapp/UniAppPageEvent.ets`）：
  - `UniAppPageEvent`：供 `AutotrackPage` 在 `trackUniAppPage` 路径下构造页面事件。

---

## UniMP 桥接机制

### 1. 门禁与校验顺序

`onUniMPEvent(appId, event, data)` 按以下顺序执行校验，任意一步异常均由顶层 `try/catch` 捕获并记录错误日志，不向宿主抛出：

1. **固定事件名过滤**：仅处理 `event === '__gio_unimp_bridge__'`，其他事件立即静默返回（不打日志，避免宿主其他小程序通信刷屏）。
2. **白名单校验**：校验 `appId` 非空且存在于 `configure` 配置的白名单中，否则 `LogUtil.debug` 后返回。
3. **SDK 初始化与模式校验**：要求 `AnalyticsCore.core.isInitializedSuccessfully()`、默认 `GrowingContext` 存在，且 `context.config.mode` 为 `ConfigMode.NewSaaS` 或 `ConfigMode.CDP`（拦截 `SaaS` 模式）。
4. **信封解析**：`data` 兼容 JSON 字符串和 `Record` 对象，提取非空 `messageType` 与载荷 `data`。
5. **分支分发**：
   - `dispatchEvent`：**先校验 `context.config.dataCollectionEnabled`**，开启时解析内部事件载荷并分发给 5 类事件构建器。
   - `setNativeUserId` / `setNativeUserIdAndUserKey` / `clearNativeUserId`：**不受 `dataCollectionEnabled` 拦截**（与宿主 `setLoginUserId`/`cleanLoginUserId` 和 `Hybrid` 行为一致，确保采集关闭期间退出登录生效），但必须满足该 `appId` 的 `allowIdentityWrite === true`。

### 2. 信封与指令协议

```typescript
// 外层信封（支持 JSON 字符串或对象）
{
  messageType: 'dispatchEvent' | 'setNativeUserId' | 'setNativeUserIdAndUserKey' | 'clearNativeUserId',
  data: Object | string
}
```

| `messageType` | `data` 格式 | 权限要求 | 行为 |
|---------------|-------------|----------|------|
| `dispatchEvent` | 事件 JSON 字符串或对象 | 白名单内即可（`LOGIN_USER_ATTRIBUTES` 需额外授权） | 校验字段后写入磁盘，`eventScene = EventScene.UniApp` |
| `setNativeUserId` | 非空 `userId` 字符串 | `allowIdentityWrite === true` | 调用 `UserIdentifier.setLoginUserId(userId, '', context)` |
| `setNativeUserIdAndUserKey` | `{ userId: string, userKey?: string }`（字符串或对象） | `allowIdentityWrite === true` | `userId` 必填；`userKey` 缺省或空串传 `''`，宿主关闭 `idMappingEnabled` 时自动忽略 `userKey` |
| `clearNativeUserId` | 任意（忽略） | `allowIdentityWrite === true` | 调用 `UserIdentifier.setLoginUserId('', '', context)` 清空 `userId` 和 `userKey` |

### 3. 支持的事件类型与字段

所有通过 `dispatchEvent` 上报的事件均具有以下统一保证：

- **`domain` 强制覆写**：始终使用白名单校验通过的宿主侧 `appId`，忽略载荷中伪造的 `domain`。
- **不携带 `pageShowTimestamp`**。
- **`timestamp` 兜底**：载荷提供有限正数时向下取整使用，否则由 `EventBuilder` 回填当前时间戳。
- **`attributes` 清洗**：仅保留 `string`、`number`、`boolean` 及元素转字符串后的数组值，过滤 `null`/`undefined`。
- **CDP 协议适配**：`CUSTOM.referralPage` 仅在 `NewSaaS` 模式写入；`VIEW_CLICK`/`VIEW_CHANGE` 的 `xcontent` 在 CDP 序列化时由 `Util.toSerializeByMeasurementProtocolV3` 自动剥离。

| `eventType` | 必填字段 | 可选字段 | 特殊规则 |
|-------------|----------|----------|----------|
| `PAGE` | `path` | `query`、`title`、`referralPage`、`protocolType`、`attributes`、`timestamp` | `protocolType` 缺省或为空时默认回填 `'unimp'` |
| `CUSTOM` | `eventName` | `path`、`query`、`referralPage`、`attributes`、`timestamp` | 支持 `onLaunch` 等无页面场景（省略 `path`/`query`）；`referralPage` 仅 `NewSaaS` 写入 |
| `VIEW_CLICK` | `path`、`xpath` | `query`、`xcontent`、`textValue`、`index`、`hyperlink`、`attributes`、`timestamp` | `index` 先向下取整再校验 `> 0`，非正整数忽略 |
| `VIEW_CHANGE` | `path`、`xpath` | `query`、`xcontent`、`textValue`、`attributes`、`timestamp` | — |
| `LOGIN_USER_ATTRIBUTES` | 非空 `attributes` | `timestamp` | 要求 `allowIdentityWrite === true`，`domain` 与其他事件一致为 `appId` |

---

## 旧版页面事件处理

`trackUniAppPage(path, attributes)` 保留原有行为，仅在 `NewSaaS` 模式且 `dataCollectionEnabled === true` 时生效：

1. 校验 SDK 初始化、`ConfigMode.NewSaaS`、`dataCollectionEnabled` 与非空 `path`。
2. 构造 `PageInfo(path, '', attributes)` 并设置 `pageInfo.eventScene = EventScene.UniApp`。
3. 交由 `AutotrackPage.sendPage(pageInfo)` 创建 `UniAppPageEvent` 并落盘。

---

## 事件场景标记

```typescript
export enum EventScene {
  Native = 0,    // 原生事件
  Hybrid,        // Hybrid 事件
  Flutter,       // Flutter 事件
  UniApp         // UniApp / UniMP 事件
}
```

- `onUniMPEvent` 上报的全部 5 类事件与 `trackUniAppPage` 上报的页面事件，落盘时统一传递 `EventScene.UniApp`，供插件回调（`Plugins.onEventWroteToDisk`）区分事件来源。

---

## 公共 API 接口

```typescript
// GrowingAnalytics.ets
export { UniApp as GrowingUniAppPlugin } from '../core/UniApp'
```

| 方法 | 签名 | 说明 |
|------|------|------|
| `configure` | `configure(permissions: Map<string, boolean> \| Record<string, boolean> \| null): void` | 配置允许接入的小程序 `appId` 白名单及身份写入权限；传 `null` 清空白名单 |
| `onUniMPEvent` | `onUniMPEvent(appId: string, event: string, data: Object \| string \| undefined): void` | 宿主在 UniMP 原生事件回调中转发事件给 SDK |
| `trackUniAppPage` | `trackUniAppPage(path: string, attributes?: AttributesType): void` | 旧版单页面事件上报接口（仅 `NewSaaS`） |

---

## 使用示例

### HarmonyOS 宿主端配置与转发

```typescript
import { GrowingAnalytics, GrowingConfig, GrowingUniAppPlugin } from '@growingio/analytics'

// 1. 初始化 SDK（NewSaaS 或 CDP 模式）
const config = new GrowingConfig().NewSaaS('您的项目ID', '您的数据源ID', '您的URL Scheme')
GrowingAnalytics.start(this.context, config)

// 2. 配置 UniMP 白名单（true 允许写入宿主登录态与用户属性，false 仅允许普通事件）
GrowingUniAppPlugin.configure({
  '__UNI__834057E': true,
  '__UNI__PARTNER': false
})

// 3. 在 UniMP 宿主事件回调中转发
function onHostUniMPEvent(appId: string, event: string, data: Object | string | undefined) {
  GrowingUniAppPlugin.onUniMPEvent(appId, event, data)
}
```

### 旧版 `trackUniAppPage` 调用（向后兼容）

```typescript
GrowingUniAppPlugin.trackUniAppPage('/pages/index/index', {
  channel: 'uniapp'
})
```

---

## 注意事项

1. **默认拒绝策略**：未调用 `configure` 配置白名单时，`onUniMPEvent` 会拒绝所有小程序事件。
2. **模式限制**：`onUniMPEvent` 仅支持 `NewSaaS` 和 `CDP` 模式，`SaaS` 模式下所有桥接事件与身份指令都会被忽略；旧版 `trackUniAppPage` 仅支持 `NewSaaS` 模式。
3. **身份写入隔离**：第三方或不受信小程序建议将白名单权限设为 `false`，防止其篡改宿主登录态或用户属性。
4. **采集开关行为**：关闭 `dataCollectionEnabled` 仅拦截 `dispatchEvent` 事件落盘，已授权小程序的登录/登出身份同步仍会生效，避免重新开启采集后出现用户归属错乱。
5. **排查手段**：开启 `config.debugEnabled = true` 后，被白名单、权限或格式校验拦截的 `__gio_unimp_bridge__` 消息均会输出 `LogUtil.debug` 日志。
