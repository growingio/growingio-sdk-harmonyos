import AbilityStage from '@ohos.app.ability.AbilityStage'
import type Want from '@ohos.app.ability.Want'
import {
  GrowingAnalytics,
  GrowingConfig,
  GrowingIgnoreFields,
  GrowingIgnoreFieldsAll,
  GrowingImpressionConfig
} from '@growingio/analytics'
import { GrowingToolsKit } from '@growingio/tools'
import DemoSettings from '../DemoSettings'

export default class EntryAbilityStage extends AbilityStage {
  onCreate(): void {
    // 初始化 SDK
    this.setupAnalytics()

    // 确保终端已授权个人隐私信息合规收集和处理后，开启 SDK 数据采集
    this.startAnalytics()
  }
  onAcceptWant(want: Want): string {
    return 'EntryAbilityStage'
  }

  setupAnalytics() {
    // ---------------- NewSaaS ----------------

    let config = new GrowingConfig().NewSaaS(
      '0a1b4118dd954ec3bcc69da5138bdb96',
      '8eeb910e0db7a73b',
      'growing.84ff920737d56b1d'
    )
    config.debugEnabled = true
    config.sessionInterval = 30
    config.dataUploadInterval = 15
    config.idMappingEnabled = true
    config.requestOptions.connectTimeout = 10
    config.requestOptions.transferTimeout = 10
    config.autotrackEnabled = true
    config.autotrackAllPages = true
    // 元素曝光（仅 NewSaaS）：全局曝光条件，可见面积 ≥ 50% 且连续可见 ≥ 1 秒；
    // 不设置时默认露出即算、无需停留，即 GrowingImpressionConfig.create(0, 0)
    config.viewImpressionConfig = GrowingImpressionConfig.create(0.5, 1)
    // config.viewImpressionEnabled = false     // 单独关闭元素曝光
    // config.viewImpressionCheckInterval = 0.5 // 曝光检测间隔，单位秒
    config.plugins = [new GrowingToolsKit()]
    // 强制登录：由 demo 的 forceLogin 页面开关控制，下次启动生效
    config.forceLogin = DemoSettings.isForceLoginEnabled(this.context)
    // config.ignoreField = GrowingIgnoreFieldsAll
    // config.ignoreField = GrowingIgnoreFields.NetworkState | GrowingIgnoreFields.PlatformVersion
    GrowingAnalytics.configure(config)

    // ---------------- CDP ----------------
    // 注意：元素曝光仅支持 NewSaaS，CDP 模式下 trackViewImpression 将被忽略

    // let config = new GrowingConfig().CDP(
    //   '0a1b4118dd954ec3bcc69da5138bdb96',
    //   '8eeb910e0db7a73b',
    //   'growing.84ff920737d56b1d',
    //   'https://cdp-api.growing.com'
    // )
    // config.debugEnabled = true
    // config.sessionInterval = 30
    // config.dataUploadInterval = 15
    // config.idMappingEnabled = true
    // config.requestOptions.connectTimeout = 10
    // config.requestOptions.transferTimeout = 10
    // config.autotrackAllPages = true
    // config.plugins = [new GrowingToolsKit()]
    // GrowingAnalytics.configure(config)

    // ---------------- SaaS ----------------
    // 注意：元素曝光仅支持 NewSaaS，SaaS 模式下 trackViewImpression 将被忽略

    // let config = new GrowingConfig().SaaS(
    //   '0a1b4118dd954ec3bcc69da5138bdb96',
    //   'growing.83cec9c13cde61b3'
    // )
    // config.debugEnabled = true
    // config.sessionInterval = 30
    // config.dataUploadInterval = 15
    // config.requestOptions.connectTimeout = 10
    // config.requestOptions.transferTimeout = 10
    // config.autotrackEnabled = true
    // config.autotrackAllPages = true
    // config.plugins = [new GrowingToolsKit()]
    // GrowingAnalytics.configure(config)

    AppStorage.setOrCreate('sdkMode', config.mode)
    AppStorage.setOrCreate('forceLogin', config.forceLogin)
  }

  startAnalytics() {
    // 在初始化 SDK 之前，可配置通用属性
    // GrowingAnalytics.setGeneralProps({ 'defaultProps':'good' })
    // let count = 0
    // GrowingAnalytics.setDynamicGeneralProps(() => {
    //   count++
    //   return { 'count' : count}
    // })
    // GrowingAnalytics.setDynamicGeneralProps(() => ({}))

    GrowingAnalytics.startAnalytics(this.context)
  }
}