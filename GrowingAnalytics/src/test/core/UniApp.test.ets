/**
 * @license
 * Copyright (C) 2026 Beijing Yishu Technology Co., Ltd.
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

import { afterEach, beforeEach, describe, expect, it } from '@ohos/hypium'
import AnalyticsCore from '../../main/ets/components/core/AnalyticsCore'
import AppInfo from '../../main/ets/components/core/AppInfo'
import GrowingContext from '../../main/ets/components/core/Context'
import DeviceInfo from '../../main/ets/components/core/DeviceInfo'
import DummyTracker from '../../main/ets/components/core/DummyTracker'
import ForceLogin from '../../main/ets/components/core/ForceLogin'
import GeneralProps from '../../main/ets/components/core/GeneralProps'
import Session from '../../main/ets/components/core/Session'
import UserIdentifier from '../../main/ets/components/core/UserIdentifier'
import { EventScene } from '../../main/ets/components/event/Event'
import EventBuilder from '../../main/ets/components/event/EventBuilder'
import EventDatabase from '../../main/ets/components/event/EventDatabase'
import EventPersistence from '../../main/ets/components/event/EventPersistence'
import PageEvent from '../../main/ets/components/event/PageEvent'
import { GrowingAnalytics, GrowingUniAppPlugin } from '../../main/ets/components/interfaces/GrowingAnalytics'
import { ConfigMode, GrowingConfig, IgnoreFieldsAll } from '../../main/ets/components/interfaces/GrowingConfig'
import Plugins, { PluginsInterface } from '../../main/ets/components/plugins/Plugins'
import { event_pb } from '../../main/ets/components/utils/protobuf/event_pb'
import { JsonParser } from '../helpers/JsonParser'

const UNIMP_BRIDGE_EVENT = '__gio_unimp_bridge__'
const TRUSTED_APP_ID = '__UNI__834057E'

class TestApplicationContext {
  on(_event: string, _callback: object): void {}
}

class TestContext {
  getApplicationContext(): TestApplicationContext {
    return new TestApplicationContext()
  }
}

class CapturedEventRecord {
  event: EventPersistence
  scene: number

  constructor(event: EventPersistence, scene: number) {
    this.event = event
    this.scene = scene
  }
}

class CaptureWrotePlugin implements PluginsInterface {
  records: CapturedEventRecord[] = []

  onEventWroteToDisk(event: EventPersistence, eventScene: number): void {
    this.records.push(new CapturedEventRecord(event, eventScene))
  }
}

async function flushMicrotasks(): Promise<void> {
  for (let i = 0; i < 10; i++) {
    await Promise.resolve()
  }
}

function resetSdkState(): void {
  GrowingUniAppPlugin.configure(null)
  AnalyticsCore.core = new DummyTracker()
  AnalyticsCore.trackers = []
  GrowingContext._reset()
  ForceLogin._reset()
  GeneralProps._reset()
  EventBuilder._reset()
  EventDatabase._reset()
  PageEvent._reset()
  Session._reset()
  UserIdentifier._reset()
  Plugins.plugins = []
  Plugins.deferDeepLink = undefined
}

function startTestSdk(
  capture: CaptureWrotePlugin,
  idMappingEnabled: boolean = true,
  dataCollectionEnabled: boolean = true,
  mode: ConfigMode = ConfigMode.NewSaaS
): GrowingContext {
  let config: GrowingConfig
  if (mode === ConfigMode.CDP) {
    config = new GrowingConfig().CDP('account-unimp', 'ds-unimp', 'growing.unimp', 'https://cdp.example.com')
  } else if (mode === ConfigMode.SaaS) {
    config = new GrowingConfig().SaaS('account-unimp', 'growing.unimp')
  } else {
    config = new GrowingConfig().NewSaaS('account-unimp', 'ds-unimp', 'growing.unimp')
  }
  config.idMappingEnabled = idMappingEnabled
  config.dataCollectionEnabled = false
  config.ignoreField = IgnoreFieldsAll
  config.plugins = [capture]

  GrowingAnalytics.start(new TestContext() as ESObject as Context, config)
  let context = GrowingContext.getDefaultContext()!
  context.eventSender = []
  context.config.dataCollectionEnabled = dataCollectionEnabled
  DeviceInfo.deviceId = 'host-device-id'
  DeviceInfo.orientation = 'PORTRAIT'
  AppInfo.domain = 'com.host.app'
  UserIdentifier.setLoginUserId('', '', context)
  return context
}

function wrapEnvelopeString(messageType: string, payload: Object | string): string {
  let envelope: Record<string, Object> = {
    'messageType': messageType,
    'data': payload
  }
  return JSON.stringify(envelope)
}

export default function uniAppTests() {
  describe('GrowingUniAppPlugin_permissions_and_gates', () => {
    let capture: CaptureWrotePlugin = new CaptureWrotePlugin()

    beforeEach(() => {
      resetSdkState()
      capture = new CaptureWrotePlugin()
    })

    afterEach(() => {
      resetSdkState()
    })

    it('未配置白名单或非白名单 appId 应静默拦截', 0, async () => {
      startTestSdk(capture)

      let payload: Record<string, Object> = {
        'eventType': 'PAGE',
        'timestamp': 1734160000001,
        'path': '/pages/home/index'
      }
      let envelope = wrapEnvelopeString('dispatchEvent', JSON.stringify(payload))

      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, envelope)
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(0)

      let perms: Map<string, boolean> = new Map()
      perms.set('__UNI__OTHER__', true)
      GrowingUniAppPlugin.configure(perms)

      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, envelope)
      GrowingUniAppPlugin.onUniMPEvent('', UNIMP_BRIDGE_EVENT, envelope)
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(0)
    })

    it('非固定事件名 __gio_unimp_bridge__ 应立即静默忽略', 0, async () => {
      startTestSdk(capture)
      let perms: Record<string, boolean> = {}
      perms[TRUSTED_APP_ID] = true
      GrowingUniAppPlugin.configure(perms)

      let customPayload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000002,
        'eventName': 'btn_click'
      }
      let envelope = wrapEnvelopeString('dispatchEvent', JSON.stringify(customPayload))

      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, 'other_event', envelope)
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(0)
    })

    it('configure 支持 Map 与 Record 防御性拷贝，null 清空白名单', 0, async () => {
      startTestSdk(capture)
      let customPayload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000003,
        'eventName': 'evt_copy'
      }
      let envelope = wrapEnvelopeString('dispatchEvent', JSON.stringify(customPayload))

      // Map defensive copy
      let mapPerms: Map<string, boolean> = new Map()
      mapPerms.set(TRUSTED_APP_ID, false)
      GrowingUniAppPlugin.configure(mapPerms)
      mapPerms.delete(TRUSTED_APP_ID)
      mapPerms.set('__UNI__MUTATED__', true)

      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, envelope)
      GrowingUniAppPlugin.onUniMPEvent('__UNI__MUTATED__', UNIMP_BRIDGE_EVENT, envelope)
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(1)

      // Record defensive copy
      let recPerms: Record<string, boolean> = {}
      recPerms[TRUSTED_APP_ID] = true
      GrowingUniAppPlugin.configure(recPerms)
      recPerms[TRUSTED_APP_ID] = false
      recPerms['__UNI__MUTATED_REC__'] = true

      GrowingUniAppPlugin.onUniMPEvent('__UNI__MUTATED_REC__', UNIMP_BRIDGE_EVENT, envelope)
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('setNativeUserId', 'u-1'))
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(1)
      expect(UserIdentifier.getUser(GrowingContext.getDefaultContext()!)!.userId).assertEqual('u-1')

      // null clears whitelist
      GrowingUniAppPlugin.configure(null)
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, envelope)
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(1)
    })

    it('SDK 未初始化时丢弃全部指令；关闭采集时仅拦截事件并放行身份指令', 0, async () => {
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      let customPayload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000004,
        'eventName': 'before_init'
      }
      let envelope = wrapEnvelopeString('dispatchEvent', JSON.stringify(customPayload))
      // Before init: both events and identity commands dropped
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, envelope)
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('setNativeUserId', 'u-before'))
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(0)

      // Initialized with dataCollectionEnabled = false: events dropped, identity commands allowed
      let context = startTestSdk(capture, true, false)
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, envelope)
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('setNativeUserId', 'u-disabled'))
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(0)
      expect(UserIdentifier.getUser(context)!.userId).assertEqual('u-disabled')

      let idWithKey: Record<string, string> = { 'userId': 'u-disabled-2', 'userKey': 'phone' }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(idWithKey))
      )
      expect(UserIdentifier.getUser(context)!.userId).assertEqual('u-disabled-2')
      expect(UserIdentifier.getUser(context)!.userKey).assertEqual('phone')

      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('clearNativeUserId', ''))
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(0)
      expect(UserIdentifier.getUser(context)!.userId).assertEqual('')
      expect(UserIdentifier.getUser(context)!.userKey).assertEqual('')
    })

    it('仅放行 NewSaaS 与 CDP 模式，SaaS 模式应拦截事件与身份指令', 0, async () => {
      let customPayload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000005,
        'eventName': 'mode_check',
        'referralPage': '/pages/prev/index'
      }
      let customEnvelope = wrapEnvelopeString('dispatchEvent', JSON.stringify(customPayload))

      // SaaS mode: blocked
      let saasContext = startTestSdk(capture, true, true, ConfigMode.SaaS)
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, customEnvelope)
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('setNativeUserId', 'u-saas'))
      await flushMicrotasks()
      expect(capture.records.length).assertEqual(0)
      expect(UserIdentifier.getUser(saasContext)!.userId).assertEqual('')

      // CDP mode: allowed, xcontent stripped by CDP serializer and CUSTOM omits referralPage
      resetSdkState()
      capture = new CaptureWrotePlugin()
      let cdpContext = startTestSdk(capture, true, true, ConfigMode.CDP)
      GrowingUniAppPlugin.configure(perms)

      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('setNativeUserId', 'u-cdp'))
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, customEnvelope)
      let clickAttrs: Record<string, string> = { 'btn': 'submit' }
      let clickPayload: Record<string, Object> = {
        'eventType': 'VIEW_CLICK',
        'timestamp': 1734160000006,
        'path': '/pages/cdp/index',
        'xpath': '/view[0]/button[0]',
        'xcontent': '/0/0',
        'attributes': clickAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('dispatchEvent', JSON.stringify(clickPayload)))
      await flushMicrotasks()

      expect(UserIdentifier.getUser(cdpContext)!.userId).assertEqual('u-cdp')
      let cdpUniRecords = capture.records.filter((r: CapturedEventRecord) => r.scene === EventScene.UniApp)
      expect(cdpUniRecords.length).assertEqual(2)
      let cdpCustomJson = new JsonParser(cdpUniRecords[0].event.data)
      expect(cdpCustomJson.getString('domain')).assertEqual(TRUSTED_APP_ID)
      expect(cdpCustomJson.getString('eventName')).assertEqual('mode_check')
      expect(cdpCustomJson.hasKey('referralPage')).assertFalse()
      let cdpClickJson = new JsonParser(cdpUniRecords[1].event.data)
      expect(cdpClickJson.getString('domain')).assertEqual(TRUSTED_APP_ID)
      expect(cdpClickJson.hasKey('xcontent')).assertFalse()
      expect(cdpClickJson.getNestedString('attributes', 'btn')).assertEqual('submit')
    })
  })

  describe('GrowingUniAppPlugin_identity_and_permissions', () => {
    let capture: CaptureWrotePlugin = new CaptureWrotePlugin()

    beforeEach(() => {
      resetSdkState()
      capture = new CaptureWrotePlugin()
    })

    afterEach(() => {
      resetSdkState()
    })

    it('allowIdentityWrite 为 false 时应拦截身份指令与 LOGIN_USER_ATTRIBUTES，但允许普通事件', 0, async () => {
      let context = startTestSdk(capture, true, true)
      UserIdentifier.setLoginUserId('host-user', 'host-key', context)

      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, false)
      GrowingUniAppPlugin.configure(perms)

      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserId', 'guest-user')
      )
      let identityPayload: Record<string, Object> = { 'userId': 'guest-user-2', 'userKey': 'phone' }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(identityPayload))
      )
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('clearNativeUserId', '')
      )
      let blockedAttrs: Record<string, string> = { 'vip': 'gold' }
      let loginAttrsPayload: Record<string, Object> = {
        'eventType': 'LOGIN_USER_ATTRIBUTES',
        'timestamp': 1734160000010,
        'attributes': blockedAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(loginAttrsPayload))
      )
      let allowedCustomPayload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000011,
        'eventName': 'allowed_custom'
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(allowedCustomPayload))
      )
      await flushMicrotasks()

      let user = UserIdentifier.getUser(context)!
      expect(user.userId).assertEqual('host-user')
      expect(user.userKey).assertEqual('host-key')
      expect(capture.records.length).assertEqual(1)
      let json = new JsonParser(capture.records[0].event.data)
      expect(json.getString('eventType')).assertEqual('CUSTOM')
      expect(json.getString('eventName')).assertEqual('allowed_custom')
    })

    it('allowIdentityWrite 为 true 时应支持 setNativeUserId、setNativeUserIdAndUserKey 与 clearNativeUserId', 0, async () => {
      let context = startTestSdk(capture, true, true)
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      // 1. setNativeUserId
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserId', 'u-100')
      )
      let user = UserIdentifier.getUser(context)!
      expect(user.userId).assertEqual('u-100')
      expect(user.userKey).assertEqual('')

      // 2. setNativeUserIdAndUserKey with userKey
      let idWithKey: Record<string, string> = { 'userId': 'u-100', 'userKey': 'phone' }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(idWithKey))
      )
      expect(user.userId).assertEqual('u-100')
      expect(user.userKey).assertEqual('phone')

      // 3. setNativeUserIdAndUserKey with empty userKey clears userKey
      let idEmptyKey: Record<string, string> = { 'userId': 'u-100', 'userKey': '' }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(idEmptyKey))
      )
      expect(user.userId).assertEqual('u-100')
      expect(user.userKey).assertEqual('')

      // 4. clearNativeUserId clears both userId and userKey
      let idWithEmail: Record<string, string> = { 'userId': 'u-200', 'userKey': 'email' }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(idWithEmail))
      )
      expect(user.userId).assertEqual('u-200')
      expect(user.userKey).assertEqual('email')

      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('clearNativeUserId', '')
      )
      expect(user.userId).assertEqual('')
      expect(user.userKey).assertEqual('')
    })

    it('宿主关闭 idMappingEnabled 时 setNativeUserIdAndUserKey 应自动忽略 userKey', 0, () => {
      let context = startTestSdk(capture, false, true)
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      let idPayload: Record<string, string> = { 'userId': 'u-noidmap', 'userKey': 'phone' }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(idPayload))
      )
      let user = UserIdentifier.getUser(context)!
      expect(user.userId).assertEqual('u-noidmap')
      expect(user.userKey).assertEqual('')
    })
  })

  describe('GrowingUniAppPlugin_events_and_serialization', () => {
    let capture: CaptureWrotePlugin = new CaptureWrotePlugin()

    beforeEach(() => {
      resetSdkState()
      capture = new CaptureWrotePlugin()
    })

    afterEach(() => {
      resetSdkState()
    })

    it('5 类事件应覆写伪造 domain、不携带 pageShowTimestamp、标记 EventScene.UniApp 且兼容 Protobuf', 0, async () => {
      startTestSdk(capture, true, true)
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      // 1. PAGE (with forged domain, pageShowTimestamp & attributes)
      let pageAttrs: Record<string, string> = { 'tab': 'detail' }
      let pagePayload: Record<string, Object> = {
        'eventType': 'PAGE',
        'timestamp': 1734160000100,
        'domain': 'evil.forged.domain',
        'pageShowTimestamp': 1734160000099,
        'path': '/pages/detail/index',
        'query': 'id=42',
        'title': 'Detail',
        'referralPage': '/pages/home/index',
        'protocolType': 'unimp',
        'attributes': pageAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(pagePayload))
      )

      // 2. CUSTOM with path/query/referralPage/attributes
      let customAttrs: Record<string, string> = { 'sku': 'sku-01', 'price': '99' }
      let customPayload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000200,
        'domain': 'evil.custom.domain',
        'eventName': 'add_to_cart',
        'path': '/pages/detail/index',
        'query': 'id=42',
        'referralPage': '/pages/home/index',
        'attributes': customAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(customPayload))
      )

      // 3. CUSTOM in onLaunch without path/query
      let launchAttrs: Record<string, string> = { 'source': 'push' }
      let launchPayload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000250,
        'eventName': 'unimp_launch',
        'attributes': launchAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(launchPayload))
      )

      // 4. VIEW_CLICK (with xcontent & attributes)
      let clickAttrs: Record<string, string> = { 'pos': 'bottom' }
      let clickPayload: Record<string, Object> = {
        'eventType': 'VIEW_CLICK',
        'timestamp': 1734160000300,
        'domain': 'evil.click.domain',
        'path': '/pages/detail/index',
        'query': 'id=42',
        'xpath': '/view[0]/button[1]',
        'xcontent': '/0/1',
        'textValue': 'Buy Now',
        'index': 2,
        'hyperlink': 'https://example.com/buy',
        'attributes': clickAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(clickPayload))
      )

      // 5. VIEW_CHANGE (with xcontent & attributes)
      let changeAttrs: Record<string, string> = { 'field': 'nickname' }
      let changePayload: Record<string, Object> = {
        'eventType': 'VIEW_CHANGE',
        'timestamp': 1734160000400,
        'domain': 'evil.change.domain',
        'path': '/pages/form/index',
        'query': 'step=1',
        'xpath': '/view[0]/input[0]',
        'xcontent': '/0/0',
        'textValue': 'hello',
        'attributes': changeAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(changePayload))
      )

      // 6. LOGIN_USER_ATTRIBUTES
      let userAttrs: Record<string, string> = { 'tier': 'platinum' }
      let userAttrPayload: Record<string, Object> = {
        'eventType': 'LOGIN_USER_ATTRIBUTES',
        'timestamp': 1734160000500,
        'domain': 'evil.user.domain',
        'attributes': userAttrs
      }
      GrowingUniAppPlugin.onUniMPEvent(
        TRUSTED_APP_ID,
        UNIMP_BRIDGE_EVENT,
        wrapEnvelopeString('dispatchEvent', JSON.stringify(userAttrPayload))
      )

      await flushMicrotasks()

      expect(capture.records.length).assertEqual(6)

      // Verify all captured events have EventScene.UniApp, trusted domain, and no pageShowTimestamp
      let dtos: event_pb.EventV3Dto[] = []
      for (let i = 0; i < capture.records.length; i++) {
        expect(capture.records[i].scene).assertEqual(EventScene.UniApp)
        let dataStr = capture.records[i].event.data
        let parser = new JsonParser(dataStr)
        expect(parser.getString('domain')).assertEqual(TRUSTED_APP_ID)
        expect(parser.hasKey('pageShowTimestamp')).assertFalse()
        let rawObj = JSON.parse(dataStr) as object
        dtos.push(event_pb.EventV3Dto.fromObject(rawObj))
      }

      // Check PAGE fields
      let pageJson = new JsonParser(capture.records[0].event.data)
      expect(pageJson.getString('eventType')).assertEqual('PAGE')
      expect(pageJson.getNumber('timestamp')).assertEqual(1734160000100)
      expect(pageJson.getString('path')).assertEqual('/pages/detail/index')
      expect(pageJson.getString('query')).assertEqual('id=42')
      expect(pageJson.getString('title')).assertEqual('Detail')
      expect(pageJson.getString('referralPage')).assertEqual('/pages/home/index')
      expect(pageJson.getString('protocolType')).assertEqual('unimp')
      expect(pageJson.getNestedString('attributes', 'tab')).assertEqual('detail')

      // Check CUSTOM with path/query/referralPage
      let customJson = new JsonParser(capture.records[1].event.data)
      expect(customJson.getString('eventType')).assertEqual('CUSTOM')
      expect(customJson.getString('eventName')).assertEqual('add_to_cart')
      expect(customJson.getString('path')).assertEqual('/pages/detail/index')
      expect(customJson.getString('query')).assertEqual('id=42')
      expect(customJson.getString('referralPage')).assertEqual('/pages/home/index')
      expect(customJson.getNestedString('attributes', 'sku')).assertEqual('sku-01')

      // Check CUSTOM onLaunch without path/query
      let launchCustomJson = new JsonParser(capture.records[2].event.data)
      expect(launchCustomJson.getString('eventType')).assertEqual('CUSTOM')
      expect(launchCustomJson.getString('eventName')).assertEqual('unimp_launch')
      expect(launchCustomJson.hasKey('path')).assertFalse()
      expect(launchCustomJson.hasKey('query')).assertFalse()
      expect(launchCustomJson.getNestedString('attributes', 'source')).assertEqual('push')

      // Check VIEW_CLICK
      let clickJson = new JsonParser(capture.records[3].event.data)
      expect(clickJson.getString('eventType')).assertEqual('VIEW_CLICK')
      expect(clickJson.getString('path')).assertEqual('/pages/detail/index')
      expect(clickJson.getString('xpath')).assertEqual('/view[0]/button[1]')
      expect(clickJson.getString('xcontent')).assertEqual('/0/1')
      expect(clickJson.getString('textValue')).assertEqual('Buy Now')
      expect(clickJson.getNumber('index')).assertEqual(2)
      expect(clickJson.getString('hyperlink')).assertEqual('https://example.com/buy')
      expect(clickJson.getNestedString('attributes', 'pos')).assertEqual('bottom')

      // Check VIEW_CHANGE
      let changeJson = new JsonParser(capture.records[4].event.data)
      expect(changeJson.getString('eventType')).assertEqual('VIEW_CHANGE')
      expect(changeJson.getString('path')).assertEqual('/pages/form/index')
      expect(changeJson.getString('xpath')).assertEqual('/view[0]/input[0]')
      expect(changeJson.getString('xcontent')).assertEqual('/0/0')
      expect(changeJson.getString('textValue')).assertEqual('hello')
      expect(changeJson.getNestedString('attributes', 'field')).assertEqual('nickname')

      // Check LOGIN_USER_ATTRIBUTES
      let userAttrJson = new JsonParser(capture.records[5].event.data)
      expect(userAttrJson.getString('eventType')).assertEqual('LOGIN_USER_ATTRIBUTES')
      expect(userAttrJson.getNestedString('attributes', 'tier')).assertEqual('platinum')

      // Verify Protobuf encode & decode round-trip for all 6 events
      let listMsg = event_pb.EventV3List.create({ values: dtos })
      let bytes: Uint8Array = event_pb.EventV3List.encode(listMsg).finish()
      expect(bytes.byteLength > 0).assertTrue()
      let decoded = event_pb.EventV3List.decode(bytes)
      expect(decoded.values.length).assertEqual(6)
      expect(decoded.values[0].domain).assertEqual(TRUSTED_APP_ID)
      expect(decoded.values[0].protocolType).assertEqual('unimp')
      expect(decoded.values[1].eventName).assertEqual('add_to_cart')
      expect(decoded.values[2].eventName).assertEqual('unimp_launch')
      expect(decoded.values[3].xpath).assertEqual('/view[0]/button[1]')
      expect(decoded.values[3].hyperlink).assertEqual('https://example.com/buy')
      expect(decoded.values[4].textValue).assertEqual('hello')
      expect(decoded.values[5].eventType).assertEqual(event_pb.EventType.LOGIN_USER_ATTRIBUTES)
    })

    it('data 兼容对象与字符串格式，PAGE 省略 protocolType 时默认回填 unimp', 0, async () => {
      startTestSdk(capture, true, true)
      let perms: Record<string, boolean> = {}
      perms[TRUSTED_APP_ID] = true
      GrowingUniAppPlugin.configure(perms)

      let innerEventObj: Record<string, Object> = {
        'eventType': 'PAGE',
        'timestamp': 1734160000600,
        'path': '/pages/object/index'
      }
      let outerObj: Record<string, Object> = {
        'messageType': 'dispatchEvent',
        'data': innerEventObj
      }
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, outerObj)

      let outerObjWithStringData: Record<string, Object> = {
        'messageType': 'setNativeUserIdAndUserKey',
        'data': { 'userId': 'u-obj', 'userKey': 'uid' } as Record<string, Object>
      }
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, outerObjWithStringData)
      await flushMicrotasks()

      expect(capture.records.length).assertEqual(1)
      let pageJson = new JsonParser(capture.records[0].event.data)
      expect(pageJson.getString('path')).assertEqual('/pages/object/index')
      expect(pageJson.getString('protocolType')).assertEqual('unimp')
      expect(pageJson.getString('domain')).assertEqual(TRUSTED_APP_ID)

      let user = UserIdentifier.getUser(GrowingContext.getDefaultContext()!)!
      expect(user.userId).assertEqual('u-obj')
      expect(user.userKey).assertEqual('uid')
    })

    it('畸形 JSON、空载荷、非法字段或未知类型均静默忽略且不抛异常', 0, async () => {
      startTestSdk(capture, true, true)
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      let emptyObj: Record<string, Object> = {}
      let unknownTypeObj: Record<string, Object> = { 'messageType': 'unknownType', 'data': '{}' }
      let unknownEvtObj: Record<string, Object> = { 'eventType': 'UNKNOWN_EVENT' }
      let pageNoPathObj: Record<string, Object> = { 'eventType': 'PAGE' }
      let customNoNameObj: Record<string, Object> = { 'eventType': 'CUSTOM' }
      let clickNoXpathObj: Record<string, Object> = { 'eventType': 'VIEW_CLICK', 'path': '/p' }
      let changeNoPathObj: Record<string, Object> = { 'eventType': 'VIEW_CHANGE', 'xpath': '/x' }
      let emptyAttrsObj: Record<string, Object> = {}
      let userAttrsEmptyObj: Record<string, Object> = {
        'eventType': 'LOGIN_USER_ATTRIBUTES',
        'attributes': emptyAttrsObj
      }
      let onlyKeyObj: Record<string, Object> = { 'userKey': 'only-key' }
      let emptyUserIdObj: Record<string, Object> = { 'userId': '', 'userKey': 'phone' }

      // 先设置一个有效用户，确认空 userId 不会误清除
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('setNativeUserId', 'u-keep'))

      let malformedInputs: Array<Object | string | undefined> = [
        undefined,
        '',
        '{bad json',
        '[]',
        '"plain-string"',
        '123',
        JSON.stringify(emptyObj),
        JSON.stringify(unknownTypeObj),
        wrapEnvelopeString('dispatchEvent', '{bad inner json'),
        wrapEnvelopeString('dispatchEvent', JSON.stringify(unknownEvtObj)),
        wrapEnvelopeString('dispatchEvent', JSON.stringify(pageNoPathObj)),
        wrapEnvelopeString('dispatchEvent', JSON.stringify(customNoNameObj)),
        wrapEnvelopeString('dispatchEvent', JSON.stringify(clickNoXpathObj)),
        wrapEnvelopeString('dispatchEvent', JSON.stringify(changeNoPathObj)),
        wrapEnvelopeString('dispatchEvent', JSON.stringify(userAttrsEmptyObj)),
        wrapEnvelopeString('setNativeUserId', ''),
        wrapEnvelopeString('setNativeUserIdAndUserKey', '{bad identity json'),
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(onlyKeyObj)),
        wrapEnvelopeString('setNativeUserIdAndUserKey', JSON.stringify(emptyUserIdObj))
      ]

      let threw = false
      try {
        for (let i = 0; i < malformedInputs.length; i++) {
          GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, malformedInputs[i])
        }
      } catch (e) {
        threw = true
      }
      await flushMicrotasks()

      expect(threw).assertFalse()
      expect(capture.records.length).assertEqual(0)
      expect(UserIdentifier.getUser(GrowingContext.getDefaultContext()!)!.userId).assertEqual('u-keep')
    })

    it('VIEW_CLICK 的 index 应先向下取整再校验大于 0', 0, async () => {
      startTestSdk(capture, true, true)
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      let fracZeroPayload: Record<string, Object> = {
        'eventType': 'VIEW_CLICK',
        'timestamp': 1734160000700,
        'path': '/pages/list/index',
        'xpath': '/view[0]/item[0]',
        'index': 0.5
      }
      let fracValidPayload: Record<string, Object> = {
        'eventType': 'VIEW_CLICK',
        'timestamp': 1734160000701,
        'path': '/pages/list/index',
        'xpath': '/view[0]/item[1]',
        'index': 2.9
      }
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('dispatchEvent', JSON.stringify(fracZeroPayload)))
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('dispatchEvent', JSON.stringify(fracValidPayload)))
      await flushMicrotasks()

      expect(capture.records.length).assertEqual(2)
      let zeroJson = new JsonParser(capture.records[0].event.data)
      expect(zeroJson.hasKey('index')).assertFalse()
      let validJson = new JsonParser(capture.records[1].event.data)
      expect(validJson.getNumber('index')).assertEqual(2)
    })

    it('attributes 数组元素仅保留原始类型并忽略非原始值与嵌套对象', 0, async () => {
      startTestSdk(capture, true, true)
      let perms: Map<string, boolean> = new Map()
      perms.set(TRUSTED_APP_ID, true)
      GrowingUniAppPlugin.configure(perms)

      let nestedObj: Record<string, string> = { 'a': '1' }
      let mixedItems: Object[] = ['ok', 42, true, nestedObj]
      let onlyObjItems: Object[] = [nestedObj]
      let attrs: Record<string, Object> = {
        'tags': mixedItems,
        'onlyObjects': onlyObjItems,
        'nested': nestedObj
      }
      let payload: Record<string, Object> = {
        'eventType': 'CUSTOM',
        'timestamp': 1734160000750,
        'eventName': 'attr_filter',
        'attributes': attrs
      }
      GrowingUniAppPlugin.onUniMPEvent(TRUSTED_APP_ID, UNIMP_BRIDGE_EVENT, wrapEnvelopeString('dispatchEvent', JSON.stringify(payload)))
      await flushMicrotasks()

      expect(capture.records.length).assertEqual(1)
      let json = new JsonParser(capture.records[0].event.data)
      expect(json.getNestedString('attributes', 'tags')).assertEqual('ok||42||true')
      expect(json.getNestedString('attributes', 'onlyObjects')).assertUndefined()
      expect(json.getNestedString('attributes', 'nested')).assertUndefined()
    })

    it('保留既有 trackUniAppPage 向后兼容', 0, async () => {
      startTestSdk(capture, true, true)

      GrowingUniAppPlugin.trackUniAppPage('/pages/legacy/index', { channel: 'uniapp' })
      await flushMicrotasks()

      expect(capture.records.length).assertEqual(1)
      let json = new JsonParser(capture.records[0].event.data)
      expect(json.getString('eventType')).assertEqual('PAGE')
      expect(json.getString('path')).assertEqual('/pages/legacy/index')
      expect(json.getNestedString('attributes', 'channel')).assertEqual('uniapp')
      expect(capture.records[0].scene).assertEqual(EventScene.UniApp)
    })
  })
}
