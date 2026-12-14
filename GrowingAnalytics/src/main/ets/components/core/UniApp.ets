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

  static create(
    eventName: string,
    path: string | undefined,
    query: string | undefined,
    attributes: AttributesType | undefined,
    timestamp: number,
    domain: string,
    context: GrowingContext
  ): UniMPBridgeCustomEvent {
    let event = new UniMPBridgeCustomEvent()
    event.eventName = eventName
    event.path = path
    event.query = query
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
  textValue: string | undefined = undefined
  index: number | undefined = undefined
  hyperlink: string | undefined = undefined

  static create(
    eventType: EventType,
    path: string,
    query: string | undefined,
    xpath: string,
    textValue: string | undefined,
    index: number | undefined,
    hyperlink: string | undefined,
    timestamp: number,
    domain: string,
    context: GrowingContext
  ): UniMPBridgeViewElementEvent {
    let event = new UniMPBridgeViewElementEvent()
    event.path = path
    event.query = query
    event.xpath = xpath
    event.textValue = textValue
    event.index = index
    event.hyperlink = hyperlink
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

export class UniApp {
  private static _permissions: Map<string, boolean> = new Map()

  static configure(permissions: Map<string, boolean> | Record<string, boolean> | null): void {
    try {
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

  static onUniMPEvent(appId: string, event: string, data: Object | string | undefined): void {
    try {
      if (event !== UNIMP_BRIDGE_EVENT) {
        return
      }
      if (typeof appId !== 'string' || appId.length === 0) {
        return
      }
      if (!UniApp._permissions.has(appId)) {
        return
      }
      let allowIdentityWrite: boolean = UniApp._permissions.get(appId) === true

      if (!AnalyticsCore.core.isInitializedSuccessfully()) {
        LogUtil.info(() => 'Failed to dispatch UniMP event, must call GrowingAnalytics.start(context, configuration) first')
        return
      }
      let context = GrowingContext.getDefaultContext()
      if (!context) {
        LogUtil.info(() => 'Failed to dispatch UniMP event, default context is undefined')
        return
      }
      if (!context.config.dataCollectionEnabled) {
        LogUtil.info(() => 'Failed to dispatch UniMP event, dataCollectionEnabled is false')
        return
      }

      let envelope = UniApp._parseRecord(data)
      if (!envelope) {
        return
      }
      let messageType = UniApp._getNonEmptyString(envelope, 'messageType')
      if (!messageType) {
        return
      }
      let payloadRaw: Object | string | undefined = envelope['data']

      if (messageType === MESSAGE_TYPE_DISPATCH_EVENT) {
        let eventRecord = UniApp._parseRecord(payloadRaw)
        if (!eventRecord) {
          return
        }
        UniApp._handleDispatchEvent(appId, allowIdentityWrite, eventRecord, context)
      } else if (messageType === MESSAGE_TYPE_SET_NATIVE_USER_ID) {
        if (!allowIdentityWrite) {
          return
        }
        if (typeof payloadRaw !== 'string' || payloadRaw.length === 0) {
          return
        }
        UserIdentifier.setLoginUserId(payloadRaw, '', context)
      } else if (messageType === MESSAGE_TYPE_SET_NATIVE_USER_ID_AND_USER_KEY) {
        if (!allowIdentityWrite) {
          return
        }
        let identityPayload = UniApp._parseRecord(payloadRaw)
        if (!identityPayload) {
          return
        }
        let userId = UniApp._getNonEmptyString(identityPayload, 'userId')
        if (!userId) {
          return
        }
        let userKey = UniApp._getString(identityPayload, 'userKey') ?? ''
        UserIdentifier.setLoginUserId(userId, userKey, context)
      } else if (messageType === MESSAGE_TYPE_CLEAR_NATIVE_USER_ID) {
        if (!allowIdentityWrite) {
          return
        }
        UserIdentifier.setLoginUserId('', '', context)
      }
    } catch (e) {
      LogUtil.error(() => 'Failed to handle UniMP event: ' + String(e))
    }
  }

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

  private static _handleDispatchEvent(
    appId: string,
    allowIdentityWrite: boolean,
    eventRecord: Record<string, Object>,
    context: GrowingContext
  ): void {
    let eventType = UniApp._getNonEmptyString(eventRecord, 'eventType')
    if (!eventType) {
      return
    }
    let timestamp = UniApp._getTimestamp(eventRecord)

    if (eventType === EventType.Page) {
      let path = UniApp._getNonEmptyString(eventRecord, 'path')
      if (!path) {
        return
      }
      let pageEvent = UniMPBridgePageEvent.create(
        path,
        UniApp._getNonEmptyString(eventRecord, 'query'),
        UniApp._getNonEmptyString(eventRecord, 'title'),
        UniApp._getNonEmptyString(eventRecord, 'referralPage'),
        UniApp._getNonEmptyString(eventRecord, 'protocolType'),
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(pageEvent, context, EventScene.UniApp)
    } else if (eventType === EventType.Custom) {
      let eventName = UniApp._getNonEmptyString(eventRecord, 'eventName')
      if (!eventName) {
        return
      }
      let customEvent = UniMPBridgeCustomEvent.create(
        eventName,
        UniApp._getNonEmptyString(eventRecord, 'path'),
        UniApp._getNonEmptyString(eventRecord, 'query'),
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
        return
      }
      let clickEvent = UniMPBridgeViewElementEvent.create(
        EventType.ViewClick,
        path,
        UniApp._getNonEmptyString(eventRecord, 'query'),
        xpath,
        UniApp._getNonEmptyString(eventRecord, 'textValue'),
        UniApp._getPositiveInt(eventRecord, 'index'),
        UniApp._getNonEmptyString(eventRecord, 'hyperlink'),
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(clickEvent, context, EventScene.UniApp)
    } else if (eventType === EventType.ViewChange) {
      let path = UniApp._getNonEmptyString(eventRecord, 'path')
      let xpath = UniApp._getNonEmptyString(eventRecord, 'xpath')
      if (!path || !xpath) {
        return
      }
      let changeEvent = UniMPBridgeViewElementEvent.create(
        EventType.ViewChange,
        path,
        UniApp._getNonEmptyString(eventRecord, 'query'),
        xpath,
        UniApp._getNonEmptyString(eventRecord, 'textValue'),
        undefined,
        undefined,
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(changeEvent, context, EventScene.UniApp)
    } else if (eventType === EventType.LoginUserAttributes) {
      if (!allowIdentityWrite) {
        return
      }
      let attributes = UniApp._extractAttributes(eventRecord['attributes'])
      if (!attributes) {
        return
      }
      let userAttrsEvent = UniMPBridgeLoginUserAttributesEvent.create(
        attributes,
        timestamp,
        appId,
        context
      )
      AnalyticsCore.writeEventToDisk(userAttrsEvent, context, EventScene.UniApp)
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
      let parsed = JSON.parse(raw) as Object
      if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return undefined
      }
      return parsed as Record<string, Object>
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
    if (typeof val === 'number' && Number.isFinite(val) && val > 0) {
      return Math.floor(val)
    }
    return undefined
  }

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
          if (item !== undefined && item !== null) {
            stringItems.push(String(item))
          }
        }
        result[key] = stringItems
        hasEntry = true
      }
    }
    return hasEntry ? result : undefined
  }
}