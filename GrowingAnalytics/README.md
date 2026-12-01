GrowingIO HarmonyOS SDK
======
![GrowingIO](https://www.growingio.com/vassets/images/home_v3/gio-logo-primary.svg)
[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/growingio/growingio-sdk-harmonyos)

## GrowingIO简介
创立于 2015 年，GrowingIO 是国内领先的一站式数据增长引擎方案服务商，属 StartDT 奇点云集团旗下品牌。**以数据智能分析为核心，GrowingIO 通过构建客户数据平台，打造增长营销闭环**，帮助企业提升数据驱动能力，赋能商业决策、实现业务增长。   
GrowingIO 专注于零售、电商、保险、酒旅航司、教育、内容社区等行业，成立以来，累计服务超过 1500 家企业级客户，获得 LVMH 集团、百事、达能、老佛爷百货、戴尔、lululemon、美素佳儿、宜家、乐高、美的、海尔、安踏、汉光百货、中原地产、上汽集团、广汽蔚来、理想汽车、招商仁和人寿、飞鹤、红星美凯龙、东方航空、滴滴、新东方、喜茶、每日优鲜、奈雪的茶、永辉超市等客户的青睐。

## SDK 简介
**GrowingIO HarmonyOS SDK** 自动采集用户访问事件，并支持手动调用相应埋点 APIs 采集埋点事件。

> 最新版本：2.10.0  
> MD5 值：d35f79196788adcf022b13cb740c6e7d  
> 开发者：北京易数科技有限公司  
> 隐私协议：https://accounts.growingio.com/user-privacy  
> 合规指南：https://growingio.github.io/growingio-sdk-docs/knowledge/compliance/harmonyosCompliance  

## 集成文档
### 通过 ohpm 中心仓集成
```c
ohpm install @growingio/analytics
```

### 通过本地 har 集成
或者，您也可以通过本地 har 集成
首先请联系您的专属项目经理或技术支持，获取最新 SDK har 静态共享包下载地址并下载，再执行以下命令：
```c
ohpm install <您所下载的 har 文件路径>
```

### 配置标准化 OHMUrl

在工程级 build-profile.json5 中配置 useNormalizedOHMUrl 为 true
```typescript
{
  "app": {
    "products": [
      {
        "buildOption": {
          "strictMode": {
            "useNormalizedOHMUrl": true
          }
        }
      }
    ]
  }
}
```

### 配置权限

在 module.json5 中配置所需权限：
```typescript
"requestPermissions": [
  {
    "name": "ohos.permission.INTERNET"
  },
  {
    "name": "ohos.permission.GET_NETWORK_INFO"
  }
]
```

### 配置混淆规则

自 SDK 2.5.0 版本起，请在应用模块的混淆规则配置文件 obfuscation-rules.txt 中配置以下保留项：

```typescript
-keep ./../oh_modules/.ohpm/oh_modules/@ohos/protobufjs
-keep ./../oh_modules/.ohpm/oh_modules/snappyjs
-keep ./../oh_modules/.ohpm/oh_modules/long
```

> 请务必验证以上相对路径的正确与否

### 初始化
在 AbilityStage 的 onCreate 方法中初始化 SDK (Stage 模型)：
```typescript
import AbilityStage from '@ohos.app.ability.AbilityStage'
import type Want from '@ohos.app.ability.Want'
import { GrowingAnalytics, GrowingConfig } from '@growingio/analytics'

// Entry类型的module对应配置的srcEntry
export default class MyAbilityStage extends AbilityStage {
  onCreate(): void {
    // 初始化 SDK
    this.setupAnalytics()
    
    // 确保终端已授权个人隐私信息合规收集和处理后，开启 SDK 数据统计分析
    this.startAnalytics()
  }
  
  onAcceptWant(want: Want): string {
    return 'MyAbilityStage'
  }
  
  setupAnalytics() {
    let config = new GrowingConfig().NewSaaS(
      'Your AccountId',
      'Your DataSourceId',
      'Your UrlScheme',
      'Your DataCollectionServerHost<Optional>'
    )
    GrowingAnalytics.configure(config)
  }

  startAnalytics() {
    GrowingAnalytics.startAnalytics(this.context)
  }
}
```

> 注意：其中 accountId/dataSourceId/urlScheme 为必填项，dataCollectionServerHost 为可选项，若不清楚请联系您的专属项目经理或技术支持

### 延迟数据统计分析

若您的应用需要延迟 SDK 数据统计分析，请使用 deferStart 接口，需确保传入的是 UIAbilityContext：

```typescript
// 确保终端已授权个人隐私信息合规收集和处理后，开启 SDK 数据统计分析
GrowingAnalytics.deferStart(getContext(this) as common.UIAbilityContext)
```

其他初始化配置项见下表，在 start 方法调用前通过`config.<配置项> = 对应值`进行配置：

| 配置项                         | 参数类型 | 默认值 | 说明                                                         |
| ------------------------------ | -------- | ------ | ------------------------------------------------------------ |
| accountId                      | string   | -      | 项目 ID (AccountID)，每个应用对应唯一值                      |
| dataSourceId                   | string   | -      | 应用的 DataSourceId，唯一值                                  |
| urlScheme                      | string   | -      | 自定义 URL Scheme                                            |
| dataCollectionServerHost       | string   | -      | 服务端部署后的 ServerHost，默认值为 https://napi.growingio.com |
| debugEnabled                   | boolean  | false  | 调试模式，开启后会输出 SDK 日志，在线上环境请关闭            |
| sessionInterval                | number   | 30     | 设置会话后台留存时长，指当前会话在应用进入后台后的最大留存时间，默认为 30 秒。另外，其他情况下也会重新生成一个新的会话，如设置用户 ID 等核心信息，重新打开数据收集等 |
| dataUploadInterval             | number   | 15     | 数据发送的间隔，默认为 15 秒。SDK 会先将事件存入数据库中，然后以每隔默认时间 15 秒向服务器发送事件包 |
| dataCollectionEnabled          | boolean  | true   | 数据收集，当数据收集关闭时，SDK 将不会再产生事件和上报事件   |
| idMappingEnabled               | boolean  | false  | 是否开启多用户身份上报                                       |
| forceLogin                     | boolean  | false  | 强制登录模式，开启后事件照常采集入库，但在调用 `identify` 设置访问用户 ID 前暂停上报，详见[设置访问用户 ID](#设置访问用户-id强制登录) |
| requestOptions.connectTimeout  | number   | 30     | 事件请求尝试建立连接的最大等待时间，默认为 30 秒             |
| requestOptions.transferTimeout | number   | 30     | 事件请求允许传输数据的最大等待时间，默认为 30 秒             |
| dataValidityPeriod             | number   | 7      | 本地未上报的事件数据有效时长，默认为 7 天                    |
| useProtobuf                    | boolean  | true   | 事件请求是否采用 Protobuf 数据格式                           |
| encryptEnabled                 | boolean  | true   | 事件请求是否开启加密传输，加密上报时，不会明文显示           |
| compressEnabled                | boolean  | true   | 事件请求是否开启压缩传输 (snappy)                            |
| ignoreField                    | number   | 0      | 可配置事件基础属性中的个人信息相关属性是否进行采集，默认采集；可选择过滤网络类型 (NetworkState)、屏幕分辨率及方向 (ScreenSize)、操作系统版本 (PlatformVersion)、设备型号 (DeviceModel) 等等事件基础属性 |

### 添加 URL Scheme

URL Scheme 是您在 GrowingIO 平台创建应用时生成的该应用的唯一标识。把 URL Scheme 添加到您的项目，以便使用 Mobile Debugger 等功能时唤醒您的应用。

1. 在 module.json5 中 EntryAbility 对应的 skills 添加 URL Scheme：
```typescript
{
  "module": {
    "abilities": [
      {
        "name": "EntryAbility",
        "skills": [
          
          // -- 添加 URL Scheme --
          {
            "actions": [
              "ohos.want.action.viewData"
            ],
            "uris": [
              {
                "scheme":"Your URL Scheme", // 替换为您的应用的 URL Scheme
                "host": "growingio/webservice"
              }
            ]
          }
          // -- 添加 URL Scheme --
          
        ]
      },
    ],
  }
}
```

2. 在 EntryAbility.ets 添加 URL Scheme 跳转处理方法
```typescript
onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
  let uri = want?.uri
  if (uri) {
    GrowingAnalytics.handleOpenURL(uri)
  }
}

onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
  let uri = want?.uri
  if (uri) {
    GrowingAnalytics.handleOpenURL(uri)
  }
}
```

### 数据采集 API

#### 初始化是否成功

`static isInitializedSuccessfully(): boolean`

返回是否初始化成功

```typescript
let success = GrowingAnalytics.isInitializedSuccessfully()
```

#### 数据采集开关

`static setDataCollectionEnabled(enabled: boolean)`

打开或关闭数据采集

```typescript
GrowingAnalytics.setDataCollectionEnabled(true)
```

#### 设置登录用户 ID

`static setLoginUserId(userId: string, userKey?: string)`

当用户登录之后调用，设置登录用户 ID 和用户 Key
如果您的 App 每次用户升级版本时无需重新登录的话，为防止用户本地缓存被清除导致的无法被识别为登录用户，建议在用户每次升级 App 版本后初次访问时重新调用 setLoginUserId 方法

> **设置用户 Key 需在初始化 SDK 时设置 `config.idMappingEnabled = true`**

##### 参数说明

| 参数      | 参数类型 | 说明                                      |
| --------- | -------- | ----------------------------------------- |
| `userId`  | `string` | 长度限制大于 0 且小于等于 1000            |
| `userkey` | `string` | 长度限制大于 0 且小于等于 1000，默认为 '' |

##### 示例

```typescript
GrowingAnalytics.setLoginUserId('user')
GrowingAnalytics.setLoginUserId('user', 'harmony')
```

#### 清除登录用户 ID

`static cleanLoginUserId()`

当用户登出之后调用，清除已经设置的登录用户ID

```typescript
GrowingAnalytics.cleanLoginUserId()
```

#### 设置访问用户 ID（强制登录）

`static identify(deviceId: string)`

开启 `config.forceLogin = true` 后，在获取到访问用户 ID（如用户登录）时调用，用该 ID 作为设备 ID 并开始上报

- 每次以强制登录模式启动都需要调用一次。SDK 将待确认事件的访问用户 ID 批量写入数据库，再开始补发
- 已确认的事件在重试和后续启动时使用本次写入的访问用户 ID
- 每次启动只有首次有效调用生效；SDK 需已初始化，且仅在开启 `forceLogin` 时有效
- 访问用户 ID 会被持久化，之后的启动在调用 `identify` 前，`getDeviceId()` 返回上次设置的值
- 未上报的事件超过 `dataValidityPeriod`（默认 7 天）会被清理，长期不调用 `identify` 会导致这部分数据丢失

##### 参数说明

| 参数       | 参数类型 | 说明                                              |
| ---------- | -------- | ------------------------------------------------- |
| `deviceId` | `string` | 访问用户 ID，不能为空字符串，超过 1000 字符会被截断（不拆分 emoji 等代理对字符） |

##### 示例

```typescript
GrowingAnalytics.identify('visitor_001')
```

#### 设置用户的地理位置

`static setLocation(latitude: number, longitude: number)`

设置用户当前的地理位置，基于WGS-84坐标

##### 参数说明

| 参数        | 参数类型 | 说明           |
| ----------- | -------- | -------------- |
| `latitude`  | `number` | 地理坐标点纬度 |
| `longitude` | `number` | 地理坐标点经度 |

##### 示例

```typescript
const latitude: number = 30.0
const longitude: number = 120.0
GrowingAnalytics.setLocation(latitude, longitude)
```

#### 清除用户的地理位置

`static cleanLocation()`

清除用户当前的地理位置

```typescript
GrowingAnalytics.cleanLocation()
```

#### 设置埋点事件

`static track(eventName: string, attributes: GrowingAttrType = {})`

发送一个埋点事件；注意：在添加发送的埋点事件代码之前，需在分析云平台事件管理界面创建埋点事件以及关联事件属性

:::info
`GrowingAttrType` 为 SDK 限定的事件属性类型，实际为：

```
{ [key: string]: string | number | boolean | string[] | number[] | boolean[] }
```
:::

##### 参数说明

| 参数         | 参数类型                                                                                                | 说明                                                    |
| ------------ |-----------------------------------------------------------------------------------------------------|-------------------------------------------------------|
| `eventName`  | `string`                                                                                            | 事件名，事件标识符                                             |
| `attributes` | `GrowingAttrType` | 事件发生时所伴随的属性信息；当事件属性关联有维度表时，属性值为对应的维度表模型 ID(记录 ID)（可选） |

##### 示例

```typescript
GrowingAnalytics.track('buyProduct1')

GrowingAnalytics.track('buyProduct2', {
  'name': 'apple',
  'money': 1000,
  'num': 100,
  'from': ['sichuan', 'guizhou', 'hunan']
})

let attributes: GrowingAttrType = {}
attributes['a'] = 'b'
GrowingAnalytics.track('buyProduct3', attributes)
```

> 详细使用示例：[埋点事件示例](https://growingio.github.io/growingio-sdk-docs/knowledge/basicknowledge/trackEventUse#埋点事件示例)

#### 事件计时器

`static trackTimerStart(eventName: string): string`

初始化一个事件计时器，参数为计时事件的事件名称，返回值为该事件计时器唯一标识

`static trackTimerPause(timerId: string)`

暂停事件计时器，参数为 trackTimer 返回的唯一标识

`static trackTimerResume(timerId: string)`

恢复事件计时器，参数为 trackTimer 返回的唯一标识

`static trackTimerEnd(timerId: string, attributes: GrowingAttrType = {})`

停止事件计时器，参数为 trackTimer 返回的唯一标识。调用该接口会自动触发删除定时器。

`static removeTimer(timerId: string)`

删除事件计时器，参数为 trackTimer 返回的唯一标识。
该接口会将标识为 timerId 的计时器置为空。调用停止计时器接口，会自动触发该接口。注意移除时不论计时器处于什么状态，都不会发送事件。

`static clearTrackTimer()`

清除所有已经注册的事件计时器。
存在所有计时器需要清除时调用。注意移除时不论计时器处于什么状态，都不会发送事件。

##### 参数说明

| 参数         | 参数类型          | 说明                                                         |
| ------------ | ----------------- | ------------------------------------------------------------ |
| `eventName`  | `string`          | 事件名，事件标识符                                           |
| `attributes` | `GrowingAttrType` | 事件发生时所伴随的属性信息；当事件属性关联有维度表时，属性值为对应的维度表模型 ID(记录 ID)（可选） |
| `timerId`    | `string`          | 计时器唯一标识符，由`trackTimerStart`返回                    |

##### 示例

```typescript
let timerId = GrowingAnalytics.trackTimerStart('eventName')
GrowingAnalytics.trackTimerPause(timerId)
GrowingAnalytics.trackTimerResume(timerId)
GrowingAnalytics.trackTimerEnd(timerId)
GrowingAnalytics.trackTimerEnd(timerId, {
  'property': 'value',
  'property2': 100
})
GrowingAnalytics.removeTimer(timerId)
GrowingAnalytics.clearTrackTimer()
```

> 注意：
>
> endTimer 时发送 CUSTOM 事件上报数据：
>
> - eventName 埋点事件标识符（trackTimerStart 传入）
> - attributes 用户自定义事件属性（trackTimerEnd 传入）
> - event_duration 事件时长 （SDK 内部根据 timerId 自动计算获取 ）
    >   event_duration 按照秒上报，小数点精度保证到毫秒
    >   event_duration 变量及其值会自动添加在 attributes 中
    >   event_duration 时间统计不会计算后台时间
> - eventName 对应的埋点事件需要在平台中**绑定**标识符为 event_duration， 且类型为小数的事件属性

#### 设置登录用户属性

`static setLoginUserAttributes(attributes: GrowingAttrType)`

以登录用户的身份定义登录用户属性，用于用户信息相关分析

##### 参数说明

| 参数         | 参数类型          | 说明         |
| ------------ | ----------------- | ------------ |
| `attributes` | `GrowingAttrType` | 用户属性信息 |

##### 示例

```typescript
GrowingAnalytics.setLoginUserAttributes({
  'name': 'ben',
  'age': 30
})
```

> 详细使用示例：[用户属性事件示例](https://growingio.github.io/growingio-sdk-docs/knowledge/basicknowledge/trackEventUse#用户属性事件示例)

#### 获取设备 ID

`static getDeviceId(): string`

获取设备 id，又称为匿名用户 id，SDK 自动生成用来定义唯一设备；调用过 `identify` 后返回访问用户 ID

```typescript
let deviceId = GrowingAnalytics.getDeviceId()
```

#### 事件通用属性

`static setGeneralProps(props: GrowingAttrType)`

为所有事件设置通用属性，多次调用，相同字段的新值将覆盖旧值；需在分析云平台事件管理界面进行事件属性的创建并设置为全局属性

`static removeGeneralProps(keys: string[])`

移除指定字段的事件通用属性

`static clearGeneralProps()`

移除所有事件通用属性

`static setDynamicGeneralProps(generator: () => GrowingAttrType)`

设置动态通用属性

##### 参数说明

| 参数    | 参数类型          | 说明                                                         |
| ------- | ----------------- | ------------------------------------------------------------ |
| `props` | `GrowingAttrType` | 事件发生时所伴随的属性信息；当事件属性关联有维度表时，属性值为对应的维度表模型 ID(记录 ID) |

##### 示例

```typescript
// 设置通用属性
GrowingAnalytics.setGeneralProps({
  'prop1': 10,
  'prop2': 'name',
  'prop3': [1, 2, 3],
  'prop4': ['a', 'b', 'c'],
  'name': 'banana'
})
// 清除指定字段的通用属性
GrowingAnalytics.removeGeneralProps(['prop1', 'prop2', 'prop3'])
// 清除通用属性
GrowingAnalytics.clearGeneralProps()
// 设置动态通用属性
GrowingAnalytics.setDynamicGeneralProps(() => {
  return {'dynamicProp' : Util.formatDate(new Date()) }
})
// 清除动态通用属性
GrowingAnalytics.setDynamicGeneralProps(() => ({}))
```

### Hybrid 打通

```typescript
static createHybridProxy(controller: webview.WebviewController, webviewId?: string): {
object: object;
name: string;
methodList: Array<string>;
controller: WebviewController;
} | undefined
```

在 Web 控件中注入 hybrid 实现打通 (javaScriptAccess 和 domStorageAccess 需同时设置为 true)：
```typescript
let url = 'https://www.example.com'
let webviewId = 'customWebviewId'
Web({ src: url, controller: this.controller})
  .javaScriptAccess(true)
  .domStorageAccess(true)
  .javaScriptProxy(GrowingAnalytics.createHybridProxy(this.controller, webviewId))
  .id(webviewId)
```

> 对应的 H5 页面需要集成 Web JS SDK 以及 App 内嵌页打通插件才能生效
> webviewId 为可选参数，该配置目的在于进行无埋点圈选时，可以圈选 hybrid 页面；如需使用该功能，请将对应的 Web 控件的唯一标识 (id) 设为相同值，并保证 webviewId 全局唯一

如果您需要注入多个 JavaScript 对象或者通过 permission 配置权限管控，请在 `onControllerAttached` 回调中使用 `registerJavaScriptProxy` 进行注入 hybrid：
```typescript
let url = 'https://www.example.com'
// 通过permission配置权限管控
let permission = 'Your Permission'
let webviewId = 'customWebviewId'
Web({ src: url, controller: this.controller})
  .javaScriptAccess(true)
  .domStorageAccess(true)
  .onControllerAttached(() => {
    let proxy = GrowingAnalytics.createHybridProxy(this.controller, webviewId)
    if (proxy) {
      this.controller.registerJavaScriptProxy(proxy.object, proxy.name, proxy.methodList, [], permission)
    }
    
    // 如果需要注入多个JavaScript对象
    let yourProxy = new YourProxy()
    if (yourProxy) {
      this.controller.registerJavaScriptProxy(yourProxy.object, yourProxy.name, yourProxy.methodList, yourProxy.asyncMethodList, permission)
    }
  })
  .id(webviewId)
```

### 多实例采集

#### 初始化多实例

```typescript
let config = new GrowingConfig().NewSaaS(
'SubTracker AccountId',
'SubTracker DataSourceId',
'SubTracker UrlScheme',
'SubTracker DataCollectionServerHost<Optional>'
)
GrowingAnalytics.startSubTracker(trackerId, config)
```

初始化配置中，`accountId/dataSourceId/dataCollectionServerHost` 都可与主实例不同，具体如下表格：

| 配置项                        | 子实例是否能单独配置 |
| ----------------------------- | -------------------- |
| accountId                     | 是                   |
| dataSourceId                  | 是                   |
| urlScheme                     | 是                   |
| dataCollectionServerHost      | 是                   |
| debugEnabled                  | 否，以主实例为准     |
| sessionInterval               | 是                   |
| dataUploadInterval            | 是                   |
| dataCollectionEnabled         | 是                   |
| idMappingEnabled              | 是                   |
| forceLogin                    | 否，以主实例为准     |
| requestOptions.connectTimeout | 是                   |
| requestOptions.transferTimeout| 是                   |
| dataValidityPeriod            | 否，以主实例为准     |
| useProtobuf                   | 是                   |
| encryptEnabled                | 是                   |
| compressEnabled               | 是                   |

**注意：初始化子实例前必须先初始化主实例**

#### 兼容 APIs

子实例可单独调用以下接口，其逻辑与其他实例相互隔离
```typescript
export interface GrowingAnalyticsInterface {
  isInitializedSuccessfully(): boolean
  setDataCollectionEnabled(enabled: boolean): void
  setLoginUserId(userId: string, userKey?: string): void
  cleanLoginUserId(): void
  
  setLoginUserAttributes(attributes: GrowingAttrType): void
  track(eventName: string, attributes: GrowingAttrType, sendTo?: string[]): void
  trackTimerStart(eventName: string): string
  trackTimerPause(timerId: string): void
  trackTimerResume(timerId: string): void
  trackTimerEnd(timerId: string, attributes: GrowingAttrType, sendTo?: string[]): void
  removeTimer(timerId: string): void
  clearTrackTimer(): void
}
```

假设子实例的 `trackerId` 为 `subTrackerId_01`，调用方式如下：
```typescript
// 获取子实例，需要先初始化该子实例，否则下述接口将无法生效
let subTracker = GrowingAnalytics.tracker('subTrackerId_01')

// 返回是否初始化成功
let success = subTracker.isInitializedSuccessfully()
if (!success) {
  return
}

// 数据采集开关
subTracker.setDataCollectionEnabled(true)

// 登录用户ID
subTracker.setLoginUserId('user')
subTracker.setLoginUserId('user', 'harmony')
subTracker.cleanLoginUserId()

// 设置埋点事件
subTracker.track('buyProduct1')
subTracker.track('buyProduct2', {
  'name': 'apple',
  'money': 1000,
  'num': 100,
  'from': ['sichuan', 'guizhou', 'hunan']
})

// 事件计时器
let timerId = subTracker.trackTimerStart('eventName')
subTracker.trackTimerPause(timerId)
subTracker.trackTimerResume(timerId)
subTracker.trackTimerEnd(timerId)
let timerId2 = subTracker.trackTimerStart('eventName2')
subTracker.trackTimerEnd(timerId2, {
  'property': 'value',
  'property2': 100
})
subTracker.removeTimer(timerId)
subTracker.clearTrackTimer()

// 设置登录用户属性
subTracker.setLoginUserAttributes({
  'name': 'ben',
  'age': 30
})

// Hybrid 打通
subTracker.createHybridProxy(this.controller)
```

#### SendTo

可使用 sendTo 功能将主实例或子实例的自定义事件转发到其他子实例：
```typescript
// 主实例track转发
GrowingAnalytics.track('buyProduct1', {}, ['subTrackerId_01', 'subTrackerId_02'])
GrowingAnalytics.track('buyProduct2', {
  'name': 'apple',
  'money': 1000,
  'num': 100,
  'from': ['sichuan', 'guizhou', 'hunan']
}, ['subTrackerId_01', 'subTrackerId_02'])

// 主实例事件计时器转发
let timerId = GrowingAnalytics.trackTimerStart('eventName')
GrowingAnalytics.trackTimerEnd(timerId, {}, ['subTrackerId_01', 'subTrackerId_02'])
let timerId2 = GrowingAnalytics.trackTimerStart('eventName2')
GrowingAnalytics.trackTimerEnd(timerId2, {
  'property': 'value',
  'property2': 100
}, ['subTrackerId_01', 'subTrackerId_02'])

// 子实例track转发
let subTracker = GrowingAnalytics.tracker('subTrackerId_01')
subTracker.track('buyProduct1', {}, ['subTrackerId_02'])
subTracker.track('buyProduct2', {
  'name': 'apple',
  'money': 1000,
  'num': 100,
  'from': ['sichuan', 'guizhou', 'hunan']
}, ['subTrackerId_02'])

// 子实例事件计时器转发
let timerId = subTracker.trackTimerStart('eventName')
subTracker.trackTimerEnd(timerId, {}, ['subTrackerId_02'])
let timerId2 = subTracker.trackTimerStart('eventName2')
subTracker.trackTimerEnd(timerId2, {
  'property': 'value',
  'property2': 100
}, ['subTrackerId_02'])
```
> 当前仅 track 和 trackTimerEnd 接口支持 sendTo 转发

## License
```
Copyright (C) 2024 Beijing Yishu Technology Co., Ltd.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

   http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
```
