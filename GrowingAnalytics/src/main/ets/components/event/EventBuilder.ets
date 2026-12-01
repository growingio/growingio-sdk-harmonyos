/**
 * @license
 * Copyright (C) 2023 Beijing Yishu Technology Co., Ltd.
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

import Event from './Event'
import AnalyticsCore, { SDK_VERSION } from '../core/AnalyticsCore'
import AppInfo from '../core/AppInfo'
import DeviceInfo from '../core/DeviceInfo'
import ForceLogin from '../core/ForceLogin'
import GrowingContext from '../core/Context'
import GrowingGeneralProps from '../core/GeneralProps'
import Session, { SessionState } from '../core/Session'
import UserIdentifier from '../core/UserIdentifier'
import { PREFERENCE_EVENT_SEQUENCE_ID } from '../utils/Constants'
import SharedPreferences from '../utils/SharedPreferences'
import Util from '../utils/Util'

export default class EventBuilder {
  private static _eventSequenceIds: Record<string, number>
  private static _pendingEvents: WeakMap<Event, boolean> = new WeakMap()

  static build<T extends Event>(event: T, context: GrowingContext): T {
    event.sessionId = Session.getSessionId(context)!
    event.appState = Session.sessionState === SessionState.Foreground ? 'FOREGROUND' : 'BACKGROUND'
    event.timestamp = event.timestamp > 0 ? event.timestamp : Date.now()
    event.sdkVersion = SDK_VERSION

    // device info
    event.platform = DeviceInfo.platform
    event.platformVersion = DeviceInfo.platformVersion
    event.screenHeight = DeviceInfo.screenHeight
    event.screenWidth = DeviceInfo.screenWidth
    event.deviceBrand = DeviceInfo.deviceBrand
    event.deviceModel = DeviceInfo.deviceModel
    event.deviceType = DeviceInfo.deviceType
    event.language = DeviceInfo.language
    event.timezoneOffset = DeviceInfo.timezoneOffset
    event.networkState = DeviceInfo.networkState

    // app info
    event.domain = event.domain || AppInfo.domain
    event.appChannel = AppInfo.appChannel
    event.appName = AppInfo.appName
    event.appVersion = AppInfo.appVersion

    event.dataSourceId = context.config.dataSourceId
    event.urlScheme = context.config.urlScheme
    event.latitude = Math.abs(AnalyticsCore.location.latitude) > 0 ? AnalyticsCore.location.latitude : undefined
    event.longitude = Math.abs(AnalyticsCore.location.longitude) > 0 ? AnalyticsCore.location.longitude : undefined

    let user = UserIdentifier.getUser(context)!
    let userId = user.userId
    event.userId = userId.length > 0 ? userId : undefined
    if (context.config.idMappingEnabled) {
      let userKey = user.userKey
      event.userKey = userKey.length > 0 ? userKey : undefined
    } else {
      event.userKey = undefined
    }

    let attributes = GrowingGeneralProps.getGeneralProps()
    if (event.attributes) {
      attributes = Util.concatObject(attributes, event.attributes)
    }
    event.attributes = Util.serializableAttributes(attributes)

    // 在动态通用属性等用户回调执行之后读取强制登录状态与 deviceId，
    // 保证回调内同步调用 identify 时，当前事件的 deviceId 与待确认标志保持一致
    let forceLoginPending = ForceLogin.isPending(context)
    event.deviceId = forceLoginPending ? DeviceInfo.deviceId : ForceLogin.getDeviceId(context)
    EventBuilder._pendingEvents.set(event, forceLoginPending)

    event.eventSequenceId = EventBuilder.updateEventSequenceId(context)
    return event
  }

  static isForceLoginPending(event: Event, context: GrowingContext): boolean {
    let pending = EventBuilder._pendingEvents.get(event)
    if (pending !== undefined) {
      return pending
    }
    return ForceLogin.isPending(context)
  }

  private static updateEventSequenceId(context: GrowingContext): number {
    let sequenceId = EventBuilder.getEventSequenceId(context) + 1
    let key = context.config.accountId + '_' + context.config.dataSourceId
    EventBuilder._eventSequenceIds[key] = sequenceId
    SharedPreferences.put(PREFERENCE_EVENT_SEQUENCE_ID, JSON.stringify(EventBuilder._eventSequenceIds))
    return sequenceId
  }

  private static getEventSequenceId(context: GrowingContext): number {
    if (!EventBuilder._eventSequenceIds) {
      let sequenceIdsString = SharedPreferences.getValue(PREFERENCE_EVENT_SEQUENCE_ID, '{}') as string
      let sequenceIds = JSON.parse(sequenceIdsString) as Record<string, number>
      EventBuilder._eventSequenceIds = sequenceIds
    }

    let key = context.config.accountId + '_' + context.config.dataSourceId
    return EventBuilder._eventSequenceIds[key] ?? 0
  }

  /** 仅供单元测试使用：重置所有静态状态，保证用例间相互隔离 */
  static _reset() {
    EventBuilder._eventSequenceIds = {}
    EventBuilder._pendingEvents = new WeakMap()
  }
}