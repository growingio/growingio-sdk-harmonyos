/**
 * @license
* Copyright (C) 2025 Beijing Yishu Technology Co., Ltd.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *   http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import AnalyticsCore from './AnalyticsCore'
import GrowingContext from './Context'
import DeviceInfo from './DeviceInfo'
import UserIdentifier from './UserIdentifier'
import AutotrackPage, { PageInfo } from '../autotrack/AutotrackPage'
import Event, { EventScene, EventType } from '../event/Event'
import EventBuilder from '../event/EventBuilder'
import { AttributesType } from '../utils/Constants'
import { ConfigMode } from '../interfaces/GrowingConfig'
import { LogUtil } from '../utils/LogUtil'

const UNIMP_BRIDGE_EVENT: string = '__gio_unimp_bridge__'
const UNIMP_DEFAULT_PROTOCOL_TYPE: string = 'unimp'
const MESSAGE_TYPE_DISPATCH_EVENT: string = 'dispatchEvent'
const MESSAGE_TYPE_SET_NATIVE_USER_ID: string = 'setNativeUserId'
const MESSAGE_TYPE_SET_NATIVE_USER_ID_AND_USER_KEY: string = 'setNativeUserIdAndUserKey'
const MESSAGE_TYPE_CLEAR_NATIVE_USER_ID: string = 'clearNativeUserId'

class UniMPBridgePageEvent extends Event {
  path: string | undefined = undefined
  query: string | undefined = undefined
  title: string | undefined = undefined
  referralPage: string | undefined = undefined
  protocolType: string | undefined = undefined
  orientation: string | undefined = undefined

  static create(
    path: string,
    query: string | undefined,
    title: string | undefined,
    referralPage: string | undefined,
    protocolType: string | undefined,
    attributes: AttributesType | undefined,
    timestamp: number,
    domain: string,
    context: GrowingContext
  ): UniMPBridgePageEvent {
    let event = new UniMPBridgePageEvent()
    event.path = path
    event.query = query
    event.title = title
    event.referralPage = referralPage
    event.protocolType = protocolType && protocolType.length > 0 ? protocolType : UNIMP_DEFAULT_PROTOCOL_TYPE
    event.attributes = attributes
    event.orientation = DeviceInfo.orientation
    event.timestamp = timestamp
    event.domain = domain
    event.eventType = EventType.Page
    return EventBuilder.build(event, context)
  }
}

class UniMPBridgeCustomEvent extends Event {
  eventName: string = ''
  path: string | undefined = undefined
  query: string | undefined = undefined
  referralPage: string | undefined = undefined

  static create(
    eventName: string,
    path: string | undefined,
    query: string | undefined,
    referralPage: string | undefined,
    attributes: AttributesType | undefined,
    timestamp: number,
    domain: string,
    context: GrowingContext
  ): UniMPBridgeCustomEvent {
    let event = new UniMPBridgeCustomEvent()
    event.eventName = eventName
    event.path = path
    event.query = query
    // referralPage 仅在 NewSaaS 模式下写入自定义事件
    if (context.config.mode === ConfigMode.NewSaaS && referralPage !== undefined && referralPage.length > 0) {
      event.referralPage = referralPage
    }
    event.attributes = attributes
    event.timestamp = timestamp
    event.domain = domain
    event.eventType = EventType.Custom
    return EventBuilder.build(event, context)
  }
}

class UniMPBridgeViewElementEvent extends Event {
  path: string | undefined = undefined
  query: string | undefined = undefined
  xpath: string | undefined = undefined
  xcontent: string | undefined = undefined
  textValue: string | undefined = undefined
  index: number | undefined = undefined
  hyperlink: string | undefined = undefined

  static create(
    eventType: EventType,
    path: string,
    query: string | undefined,
    xpath: string,
    xcontent: string | undefined,
    textValue: string | undefined,
    index: number | undefined,
    hyperlink: string | undefined,
    attributes: AttributesType | undefined,
    timestamp: number,
    domain: string,
    context: GrowingContext
  ): UniMPBridgeViewElementEvent {
    let event = new UniMPBridgeViewElementEvent()
    event.path = path
    event.query = query
    event.xpath = xpath
    event.xcontent = xcontent
    event.textValue = textValue
    event.index = index
    event.hyperlink = hyperlink
    event.attributes = attributes
    event.timestamp = timestamp
    event.domain = domain
    event.eventType = eventType
    return EventBuilder.build(event, context)
  }
}

class UniMPBridgeLoginUserAttributesEvent extends Event {
  static create(
    attributes: AttributesType,
    timestamp: number,
    domain: string,
    context: GrowingContext
  ): UniMPBridgeLoginUserAttributesEvent {
    let event = new UniMPBridgeLoginUserAttributesEvent()
    event.attributes = attributes
    event.timestamp = timestamp
    event.domain = domain
    event.eventType = EventType.LoginUserAttributes
    return EventBuilder.build(event, context)
  }
}

/**
 * UniMP 小程序桥接插件，负责白名单鉴权、桥接消息校验与事件/身份转发。
 */
export class UniApp {
  private static _permissions: Map<string, boolean> = new Map()

  /**
   * 配置允许通过 UniMP 桥接上报数据的小程序白名单与身份写入权限。
   * 传入 null 时清空白名单，拒绝所有未配置的小程序。
   */
  static configure(permissions: Map<string, boolean> | Record<string, boolean> | null): void {
    try {
      // 构造全新 Map 快照替换白名单，隔离外部对象后续变更
      let next: Map<string, boolean> = new Map()
      if (permissions === null || permissions === undefined) {
        UniApp._permissions = next
        return
      }
      if (permissions instanceof Map) {
        permissions.forEach((allowIdentityWrite: boolean, appId: string) => {
          if (typeof appId === 'string' && appId.length > 0) {
            next.set(appId, allowIdentityWrite === true)
          }
        })
      } else if (typeof permissions === 'object') {
        let record = permissions as Record<string, boolean>
        let keys = Object.keys(record)
        for (let i = 0; i < keys.length; i++) {
          let appId = keys[i]
          if (appId.length > 0) {
            next.set(appId, record[appId] === true)
          }
        }
      }
      UniApp._permissions = next
    } catch (e) {
      LogUtil.error(() => 'Failed to configure UniApp permissions: ' + String(e))
    }
  }

  /**
   * 接收宿主从 UniMP 回调转发的小程序桥接事件。
   * 仅处理事件名为 `__gio_unimp_bridge__` 且命中白名单的消息，
   * 在 SDK 已初始化且处于 NewSaaS / CDP 模式时按 messageType 分发事件或身份操作。
   */
  static onUniMPEvent(appId: string, event: string, data: Object | string | undefined): void {
    try {
      // 1. 仅处理约定的桥接事件名，并校验 appId 命中白名单
      if (event !== UNIMP_BRIDGE_EVENT) {
        return
      }
      if (typeof appId !== 'string' || appId.length === 0) {
        LogUtil.debug(() => 'Ignored UniMP event: empty or invalid appId')
        return
      }
      if (!UniApp._permissions.has(appId)) {
        LogUtil.debug(() => 'Ignored UniMP event: appId is not in whitelist: ' + appId)
        return
      }
      let allowIdentityWrite: boolean = UniApp._permissions.get(appId) === true

      // 2. 校验 SDK 已完成初始化且处于支持的采集模式（NewSaaS / CDP）
      if (!AnalyticsCore.core.isInitializedSuccessfully()) {
        LogUtil.info(() => 'Failed to dispatch UniMP event, must call GrowingAnalytics.start(context, configuration) first')
        return
      }
      let context = GrowingContext.getDefaultContext()
      if (!context) {
        LogUtil.info(() => 'Failed to dispatch UniMP event, default context is undefined')
        return
      }
      if (context.config.mode !== ConfigMode.NewSaaS && context.config.mode !== ConfigMode.CDP) {
        LogUtil.info(() => 'Failed to dispatch UniMP event, only NewSaaS and CDP modes are supported')
        return
      }

      // 3. 解析消息信封并提取 messageType 与内层载荷
      let envelope = UniApp._parseRecord(data)
      if (!envelope) {
        LogUtil.debug(() => 'Ignored UniMP event: invalid envelope payload for appId: ' + appId)
        return
      }
      let messageType = UniApp._getNonEmptyString(envelope, 'messageType')
      if (!messageType) {
        LogUtil.debug(() => 'Ignored UniMP event: missing messageType for appId: ' + appId)
        return
      }
      let payloadRaw: Object | string | undefined = envelope['data']

      // 4. 分发处理：dispatchEvent 受 dataCollectionEnabled 门控；身份操作受 allowIdentityWrite 门控
      if (messageType === MESSAGE_TYPE_DISPATCH_EVENT) {
        if (!context.config.dataCollectionEnabled) {
          LogUtil.info(() => 'Failed to dispatch UniMP event, dataCollectionEnabled is false')
          return
        }
        let eventRecord = UniApp._parseRecord(payloadRaw)
        if (!eventRecord) {
          LogUtil.debug(() => 'Ignored UniMP event: invalid dispatchEvent data for appId: ' + appId)
          return
        }
        UniApp._handleDispatchEvent(appId, allowIdentityWrite, eventRecord, context)
      } else if (messageType === MESSAGE_TYPE_SET_NATIVE_USER_ID) {
        if (!allowIdentityWrite) {
          LogUtil.debug(() => 'Ignored UniMP setNativeUserId: identity write not permitted for appId: ' + appId)
          return
        }
        if (typeof payloadRaw !== 'string' || payloadRaw.length === 0) {
          LogUtil.debug(() => 'Ignored UniMP setNativeUserId: empty or non-string userId for appId: ' + appId)
          return
        }
        UserIdentifier.setLoginUserId(payloadRaw, '', context)
      } else if (messageType === MESSAGE_TYPE_SET_NATIVE_USER_ID_AND_USER_KEY) {
        if (!allowIdentityWrite) {
          LogUtil.debug(() => 'Ignored UniMP setNativeUserIdAndUserKey: identity write not permitted for appId: ' + appId)
          return
        }
        let identityPayload = UniApp._parseRecord(payloadRaw)
        if (!identityPayload) {
          LogUtil.debug(() => 'Ignored UniMP setNativeUserIdAndUserKey: invalid payload for appId: ' + appId)
          return
        }
        let userId = UniApp._getNonEmptyString(identityPayload, 'userId')
        if (!userId) {
          LogUtil.debug(() => 'Ignored UniMP setNativeUserIdAndUserKey: missing userId for appId: ' + appId)
          return
        }
        let userKey = UniApp._getString(identityPayload, 'userKey') ?? ''
        UserIdentifier.setLoginUserId(userId, userKey, context)
      } else if (messageType === MESSAGE_TYPE_CLEAR_NATIVE_USER_ID) {
        if (!allowIdentityWrite) {
          LogUtil.debug(() => 'Ignored UniMP clearNativeUserId: identity write not permitted for appId: ' + appId)
          return
        }
        UserIdentifier.setLoginUserId('', '', context)
      } else {
        LogUtil.debug(() => 'Ignored UniMP event: unknown messageType: ' + messageType)
      }
    } catch (e) {
      LogUtil.error(() => 'Failed to handle UniMP event: ' + String(e))
    }
  }

  /**
   * 直接以 UniApp 场景手动上报页面事件（仅在 NewSaaS 模式且允许采集时生效）。
   */
  static trackUniAppPage(path: string, attributes: AttributesType = {}) {
    let context = GrowingContext.getDefaultContext() as GrowingContext
    if (!context) {
      LogUtil.info(() => 'Failed to dispatch UniApp event, must call GrowingAnalytics.start(context, configuration) first')
      return
    }
    if (context.config.mode != ConfigMode.NewSaaS) {
      LogUtil.info(() => 'Failed to dispatch UniApp event, must be New SaaS mode')
      return
    }
    if (!context.config.dataCollectionEnabled) {
      LogUtil.info(() => 'Failed to dispatch UniApp event, dataCollectionEnabled is false')
      return
    }

    if (path == null || path == undefined || path.length == 0) {
      LogUtil.warn(() => 'Failed to dispatch UniApp event, path is undefined')
      return
    }
    let pageInfo = new PageInfo(path, '', attributes)
    pageInfo.eventScene = EventScene.UniApp
    AutotrackPage.sendPage(pageInfo)
  }

  /**
   * 解析 dispatchEvent 载荷并构造对应事件写入本地采集队列，统一以可信 appId 覆写 domain。
   */
  private static _handleDispatchEvent(
    appId: string,
    allowIdentityWrite: boolean,
    eventRecord: Record<string, Object>,
    context: GrowingContext
  ): void {
    let eventType = UniApp._getNonEmptyString(eventRecord, 'eventType')
    if (!eventType) {
      LogUtil.debug(() => 'Ignored UniMP dispatchEvent: missing eventType for appId: ' + appId)
      return
    }
    // 提取正整数时间戳；非法或缺失时传 0，由 EventBuilder 填充当前时间
    let timestamp = UniApp._getTimestamp(eventRecord)

    if (eventType === EventType.Page) {
      let path = UniApp._getNonEmptyString(eventRecord, 'path')
      if (!path) {
        LogUtil.debug(() => 'Ignored UniMP PAGE event: missing path for appId: ' + appId)
        return
      }
      let pageEvent = UniMPBridgePageEvent.create(
        path,
        UniApp._getNonEmptyString(eventRecord, 'query'),
        UniApp._getNonEmptyString(eventRecord, 'title'),
        UniApp._getNonEmptyString(eventRecord, 'referralPage'),
        UniApp._getNonEmptyString(eventRecord, 'protocolType'),
        UniApp._extractAttributes(eventRecord['attributes']),
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(pageEvent, context, EventScene.UniApp)
    } else if (eventType === EventType.Custom) {
      let eventName = UniApp._getNonEmptyString(eventRecord, 'eventName')
      if (!eventName) {
        LogUtil.debug(() => 'Ignored UniMP CUSTOM event: missing eventName for appId: ' + appId)
        return
      }
      let customEvent = UniMPBridgeCustomEvent.create(
        eventName,
        UniApp._getNonEmptyString(eventRecord, 'path'),
        UniApp._getNonEmptyString(eventRecord, 'query'),
        UniApp._getNonEmptyString(eventRecord, 'referralPage'),
        UniApp._extractAttributes(eventRecord['attributes']),
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(customEvent, context, EventScene.UniApp)
    } else if (eventType === EventType.ViewClick) {
      let path = UniApp._getNonEmptyString(eventRecord, 'path')
      let xpath = UniApp._getNonEmptyString(eventRecord, 'xpath')
      if (!path || !xpath) {
        LogUtil.debug(() => 'Ignored UniMP VIEW_CLICK event: missing path or xpath for appId: ' + appId)
        return
      }
      let clickEvent = UniMPBridgeViewElementEvent.create(
        EventType.ViewClick,
        path,
        UniApp._getNonEmptyString(eventRecord, 'query'),
        xpath,
        UniApp._getNonEmptyString(eventRecord, 'xcontent'),
        UniApp._getNonEmptyString(eventRecord, 'textValue'),
        UniApp._getPositiveInt(eventRecord, 'index'),
        UniApp._getNonEmptyString(eventRecord, 'hyperlink'),
        UniApp._extractAttributes(eventRecord['attributes']),
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(clickEvent, context, EventScene.UniApp)
    } else if (eventType === EventType.ViewChange) {
      let path = UniApp._getNonEmptyString(eventRecord, 'path')
      let xpath = UniApp._getNonEmptyString(eventRecord, 'xpath')
      if (!path || !xpath) {
        LogUtil.debug(() => 'Ignored UniMP VIEW_CHANGE event: missing path or xpath for appId: ' + appId)
        return
      }
      let changeEvent = UniMPBridgeViewElementEvent.create(
        EventType.ViewChange,
        path,
        UniApp._getNonEmptyString(eventRecord, 'query'),
        xpath,
        UniApp._getNonEmptyString(eventRecord, 'xcontent'),
        UniApp._getNonEmptyString(eventRecord, 'textValue'),
        undefined,
        undefined,
        UniApp._extractAttributes(eventRecord['attributes']),
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(changeEvent, context, EventScene.UniApp)
    } else if (eventType === EventType.LoginUserAttributes) {
      if (!allowIdentityWrite) {
        LogUtil.debug(() => 'Ignored UniMP LOGIN_USER_ATTRIBUTES: identity write not permitted for appId: ' + appId)
        return
      }
      let attributes = UniApp._extractAttributes(eventRecord['attributes'])
      if (!attributes) {
        LogUtil.debug(() => 'Ignored UniMP LOGIN_USER_ATTRIBUTES: missing or empty attributes for appId: ' + appId)
        return
      }
      let userAttrsEvent = UniMPBridgeLoginUserAttributesEvent.create(
        attributes,
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(userAttrsEvent, context, EventScene.UniApp)
    } else {
      LogUtil.debug(() => 'Ignored UniMP dispatchEvent: unknown eventType: ' + eventType)
    }
  }

  private static _parseRecord(raw: Object | string | undefined | null): Record<string, Object> | undefined {
    if (raw === undefined || raw === null) {
      return undefined
    }
    if (typeof raw === 'string') {
      if (raw.length === 0) {
        return undefined
      }
      try {
        let parsed = JSON.parse(raw) as Object
        if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
          return undefined
        }
        return parsed as Record<string, Object>
      } catch (_e) {
        return undefined
      }
    }
    if (typeof raw === 'object' && !Array.isArray(raw)) {
      return raw as Record<string, Object>
    }
    return undefined
  }

  private static _getString(record: Record<string, Object>, key: string): string | undefined {
    let val = record[key]
    return typeof val === 'string' ? val : undefined
  }

  private static _getNonEmptyString(record: Record<string, Object>, key: string): string | undefined {
    let val = record[key]
    return typeof val === 'string' && val.length > 0 ? val : undefined
  }

  private static _getTimestamp(record: Record<string, Object>): number {
    let val = record['timestamp']
    if (typeof val === 'number' && Number.isFinite(val) && val > 0) {
      return Math.floor(val)
    }
    return 0
  }

  private static _getPositiveInt(record: Record<string, Object>, key: string): number | undefined {
    let val = record[key]
    if (typeof val === 'number' && Number.isFinite(val)) {
      let floored = Math.floor(val)
      if (floored > 0) {
        return floored
      }
    }
    return undefined
  }

  /**
   * 提取合法事件属性，保留基础类型值以及由基础类型元素构成的数组（统一转为字符串数组）。
   */
  private static _extractAttributes(raw: Object | undefined): AttributesType | undefined {
    if (raw === undefined || raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
      return undefined
    }
    let source = raw as Record<string, Object>
    let keys = Object.keys(source)
    let result: AttributesType = {}
    let hasEntry = false
    for (let i = 0; i < keys.length; i++) {
      let key = keys[i]
      let value = source[key]
      if (value === undefined || value === null) {
        continue
      }
      if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') {
        result[key] = value
        hasEntry = true
      } else if (Array.isArray(value)) {
        let items = value as Object[]
        let stringItems: string[] = []
        for (let j = 0; j < items.length; j++) {
          let item = items[j]
          if (typeof item === 'string' || typeof item === 'number' || typeof item === 'boolean') {
            stringItems.push(String(item))
          }
        }
        if (stringItems.length > 0) {
          result[key] = stringItems
          hasEntry = true
        }
      }
    }
    return hasEntry ? result : undefined
  }
}