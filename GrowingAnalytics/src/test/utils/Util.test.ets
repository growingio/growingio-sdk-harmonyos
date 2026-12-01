import { describe, it, expect } from '@ohos/hypium'
import Util from '../../main/ets/components/utils/Util'
import { AttributesType } from '../../main/ets/components/utils/Constants'
import { JsonParser } from '../helpers/JsonParser'

// ─── 测试用事件数据接口（模块顶层声明，符合 ArkTS arkts-no-untyped-obj-literals 规则）

interface CustomEventData {
  eventType: string
  eventSequenceId: number
  deviceId: string
  sessionId: string
  domain: string
  timestamp: number
  userId: string | undefined
  eventName: string
  attributes: AttributesType | undefined
  path: string
  pageShowTimestamp: number
}

interface PageEventData {
  eventType: string
  eventSequenceId: number
  deviceId: string
  sessionId: string
  domain: string
  timestamp: number
  userId: string | undefined
  path: string
  query: string
  title: string
  referralPage: string
  attributes: AttributesType | undefined
}

interface VisitEventData {
  eventType: string
  eventSequenceId: number
  deviceId: string
  sessionId: string
  domain: string
  timestamp: number
  userId: string | undefined
  sdkVersion: string
  screenHeight: number
  screenWidth: number
  deviceBrand: string
  deviceModel: string
  platform: string
  platformVersion: string
  appVersion: string
  appName: string
  urlScheme: string
  language: string
  latitude: number | undefined
  longitude: number | undefined
}

interface AppClosedEventData {
  eventType: string
  eventSequenceId: number
  deviceId: string
  sessionId: string
  domain: string
  timestamp: number
  userId: string | undefined
  path: string
}

interface SaaSViewElementEventData {
  eventType: string
  eventSequenceId: number
  deviceId: string
  sessionId: string
  domain: string
  timestamp: number
  userId: string | undefined
  pageShowTimestamp: number | undefined
  path: string
  query: string | undefined
  latitude: number | undefined
  longitude: number | undefined
  xpath: string
  textValue: string | undefined
  hyperlink: string | undefined
  index: number | undefined
}

interface V3SimpleEventData {
  eventType: string
  eventName: string
  timezoneOffset: string
}

interface V3ViewClickEventData {
  eventType: string
  xpath: string
  xcontent: string | null
}

interface V3PurchaseEventData {
  eventType: string
  eventName: string
  eventSequenceId: number
}

interface ValidateSizeSmallEvent {
  eventType: string
  eventName: string
  attributes: AttributesType
}

interface ValidateSizeBigEvent {
  eventType: string
  attributes: AttributesType
}

// ─── 模块顶层辅助函数（ArkTS 不允许嵌套函数，必须在 describe 外声明）

function makeBase(): CustomEventData {
  let attrs: AttributesType = {}
  attrs['source'] = 'home'
  return {
    eventType: 'CUSTOM',
    eventSequenceId: 7,
    deviceId: 'device-abc',
    sessionId: 'session-xyz',
    domain: 'com.example.app',
    timestamp: 1700000000000,
    userId: 'user-001',
    eventName: 'btn_click',
    attributes: attrs,
    path: '/home',
    pageShowTimestamp: 1699999990000
  }
}

function makeViewClickEvent(): SaaSViewElementEventData {
  return {
    eventType: 'VIEW_CLICK',
    eventSequenceId: 10,
    deviceId: 'dev-111',
    sessionId: 'sess-aaa',
    domain: 'com.example.app',
    timestamp: 1700000000000,
    userId: 'user-1',
    pageShowTimestamp: 1699999990000,
    path: '/home/detail',
    query: undefined,
    latitude: undefined,
    longitude: undefined,
    xpath: '/Page/Button[0]',
    textValue: 'Click Me',
    hyperlink: undefined,
    index: undefined
  }
}

function makePageEvent(): PageEventData {
  return {
    eventType: 'PAGE',
    eventSequenceId: 1,
    deviceId: 'd',
    sessionId: 's',
    domain: 'com.x',
    timestamp: 0,
    userId: undefined,
    path: '/page',
    query: '',
    title: 'Home',
    referralPage: '',
    attributes: undefined
  }
}

export default function utilTests() {

  // ─── serializableAttributes ───────────────────────────────────────────────

  describe('Util_serializableAttributes', () => {

    it('数组值应被转换为 || 分隔字符串', 0, () => {
      let result = Util.serializableAttributes({ tags: ['a', 'b', 'c'] })
      expect(result!['tags']).assertEqual('a||b||c')
    })

    it('空数组应被转换为空字符串', 0, () => {
      let result = Util.serializableAttributes({ empty: [] })
      expect(result!['empty']).assertEqual('')
    })

    it('数字值应被转换为字符串', 0, () => {
      let result = Util.serializableAttributes({ score: 99 })
      expect(result!['score']).assertEqual('99')
    })

    it('布尔值应被转换为字符串', 0, () => {
      let result = Util.serializableAttributes({ active: true })
      expect(result!['active']).assertEqual('true')
    })

    it('字符串值应原样保留（String 幂等）', 0, () => {
      let result = Util.serializableAttributes({ name: 'GrowingIO' })
      expect(result!['name']).assertEqual('GrowingIO')
    })

    it('空对象应返回 undefined', 0, () => {
      let result = Util.serializableAttributes({})
      expect(result).assertUndefined()
    })

    it('混合类型的 object 应全部转为字符串', 0, () => {
      let result = Util.serializableAttributes({ a: 1, b: true, c: 'x', d: [1, 2] })
      expect(result!['a']).assertEqual('1')
      expect(result!['b']).assertEqual('true')
      expect(result!['c']).assertEqual('x')
      expect(result!['d']).assertEqual('1||2')
    })
  })

  // ─── mapToObject ──────────────────────────────────────────────────────────

  describe('Util_mapToObject', () => {

    it('Map 转换后键值对应正确', 0, () => {
      let map: Map<string, string> = new Map([['k1', 'v1'], ['k2', 'v2']])
      let obj = Util.mapToObject(map)
      expect(obj['k1']).assertEqual('v1')
      expect(obj['k2']).assertEqual('v2')
    })

    it('空 Map 应返回空对象', 0, () => {
      let obj = Util.mapToObject(new Map())
      expect(Object.keys(obj).length).assertEqual(0)
    })
  })

  // ─── concatObject ─────────────────────────────────────────────────────────

  describe('Util_concatObject', () => {

    it('后者字段覆盖前者同名字段', 0, () => {
      let result = Util.concatObject({ x: '1', y: '2' }, { y: '99', z: '3' })
      expect(result['x']).assertEqual('1')
      expect(result['y']).assertEqual('99')
      expect(result['z']).assertEqual('3')
    })

    it('两个空对象合并仍为空对象', 0, () => {
      let result = Util.concatObject({}, {})
      expect(Object.keys(result).length).assertEqual(0)
    })
  })

  // ─── removeKeysForObject ──────────────────────────────────────────────────

  describe('Util_removeKeysForObject', () => {

    it('指定的 key 应被删除', 0, () => {
      let obj: AttributesType = { a: '1', b: '2', c: '3' }
      Util.removeKeysForObject(['a', 'c'], obj)
      expect(obj['a']).assertUndefined()
      expect(obj['c']).assertUndefined()
    })

    it('未指定的 key 应保留', 0, () => {
      let obj: AttributesType = { a: '1', b: '2' }
      Util.removeKeysForObject(['a'], obj)
      expect(obj['b']).assertEqual('2')
    })

    it('删除不存在的 key 不应抛出异常', 0, () => {
      let obj: AttributesType = { a: '1' }
      Util.removeKeysForObject(['nonexistent'], obj)
      expect(obj['a']).assertEqual('1')
    })
  })

  // ─── sizeOfEventString ────────────────────────────────────────────────────

  describe('Util_sizeOfEventString', () => {

    it('纯 ASCII 字符串：字节数等于字符数', 0, () => {
      expect(Util.sizeOfEventString('hello')).assertEqual(5)
    })

    it('中文字符：UTF-8 每字符 3 字节', 0, () => {
      expect(Util.sizeOfEventString('你好')).assertEqual(6)
    })

    it('空字符串：字节数为 0', 0, () => {
      expect(Util.sizeOfEventString('')).assertEqual(0)
    })

    it('混合 ASCII 和中文', 0, () => {
      // 'a' = 1 byte, '中' = 3 bytes → 共 4 bytes
      expect(Util.sizeOfEventString('a中')).assertEqual(4)
    })
  })

  // ─── getHintFromTime ──────────────────────────────────────────────────────

  describe('Util_getHintFromTime', () => {

    it('应提取时间戳十六进制的最低字节', 0, () => {
      // 0xFF 最低字节 = 0xFF = 255
      expect(Util.getHintFromTime(0xFF)[0]).assertEqual(255)
    })

    it('0xABCD 最低字节应为 0xCD = 205', 0, () => {
      expect(Util.getHintFromTime(0xABCD)[0]).assertEqual(0xCD)
    })

    it('时间戳为 0 时 hint 为 0', 0, () => {
      expect(Util.getHintFromTime(0)[0]).assertEqual(0)
    })
  })

  // ─── encrypt ──────────────────────────────────────────────────────────────

  describe('Util_encrypt', () => {

    it('XOR 自反性：加密两次应还原原文', 0, () => {
      let buf = new ArrayBuffer(5)
      let view = new Uint8Array(buf)
      view.set([0xDE, 0xAD, 0xBE, 0xEF, 0x42])

      let time = 1700000000255 // 末字节 0xFF
      let encrypted = Util.encrypt(buf, time)
      let decrypted = Util.encrypt(encrypted, time)

      let result = new Uint8Array(decrypted)
      expect(result[0]).assertEqual(0xDE)
      expect(result[1]).assertEqual(0xAD)
      expect(result[2]).assertEqual(0xBE)
      expect(result[3]).assertEqual(0xEF)
      expect(result[4]).assertEqual(0x42)
    })

    it('hint 为 0 时数据不变（XOR 0 恒等）', 0, () => {
      let buf = new ArrayBuffer(3)
      let view = new Uint8Array(buf)
      view.set([0x01, 0x02, 0x03])

      let encrypted = Util.encrypt(buf, 0x100) // 末字节 0x00，hint=0
      let result = new Uint8Array(encrypted)
      expect(result[0]).assertEqual(0x01)
      expect(result[1]).assertEqual(0x02)
      expect(result[2]).assertEqual(0x03)
    })

    it('加密结果长度与原始数据长度相同', 0, () => {
      let buf = new ArrayBuffer(10)
      let encrypted = Util.encrypt(buf, Date.now())
      expect(encrypted.byteLength).assertEqual(10)
    })
  })

  // ─── validateEventSize ────────────────────────────────────────────────────

  describe('Util_validateEventSize', () => {

    it('小事件（远小于 1.8MB）应通过校验', 0, () => {
      let attrs: AttributesType = { key: 'value' }
      let event: ValidateSizeSmallEvent = {
        eventType: 'CUSTOM',
        eventName: 'btn_click',
        attributes: attrs
      }
      let result = Util.validateEventSize(event)
      expect(result.isValid).assertTrue()
    })

    it('超过 1.8MB 的事件应返回 isValid=false', 0, () => {
      let bigValue = 'x'.repeat(2 * 1024 * 1024)
      let attrs: AttributesType = { key: bigValue }
      let event: ValidateSizeBigEvent = { eventType: 'CUSTOM', attributes: attrs }
      let result = Util.validateEventSize(event)
      expect(result.isValid).assertFalse()
    })

    it('超大事件的 attributes 应包含 growing_error_msg', 0, () => {
      let bigValue = 'x'.repeat(2 * 1024 * 1024)
      let attrs: AttributesType = { key: bigValue }
      let event: ValidateSizeBigEvent = { eventType: 'CUSTOM', attributes: attrs }
      let result = Util.validateEventSize(event)
      let errMsg = result.attributes['growing_error_msg'] as string
      expect(errMsg.indexOf('exceeds maximum limit')).assertLarger(-1)
    })
  })

  // ─── toSerializeByMeasurementProtocolV2 ──────────────────────────────────

  describe('Util_toSerializeByMeasurementProtocolV2_CUSTOM', () => {

    it('t 字段应为 cstm', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeBase(), 'WIFI'))
      expect(json.getString('t')).assertEqual('cstm')
    })

    it('n 字段应等于 eventName', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeBase(), 'WIFI'))
      expect(json.getString('n')).assertEqual('btn_click')
    })

    it('esid 和 gesid 应等于 eventSequenceId', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeBase(), 'WIFI'))
      expect(json.getNumber('esid')).assertEqual(7)
      expect(json.getNumber('gesid')).assertEqual(7)
    })

    it('u 字段应等于 deviceId', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeBase(), 'WIFI'))
      expect(json.getString('u')).assertEqual('device-abc')
    })

    it('s 字段应等于 sessionId', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeBase(), 'WIFI'))
      expect(json.getString('s')).assertEqual('session-xyz')
    })

    it('cs1 字段在有 userId 时应有值', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeBase(), 'WIFI'))
      expect(json.getString('cs1')).assertEqual('user-001')
    })

    it('cs1 字段在 userId 为 undefined 时应为 undefined', 0, () => {
      let base = makeBase()
      base.userId = undefined
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(base, 'WIFI'))
      expect(json.hasKey('cs1')).assertFalse()
    })
  })

  describe('Util_toSerializeByMeasurementProtocolV2_NetworkStateMapping', () => {

    it('networkState=WIFI → r=WIFI', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makePageEvent(), 'WIFI'))
      expect(json.getString('r')).assertEqual('WIFI')
    })

    it('networkState=5G → r=CELL', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makePageEvent(), '5G'))
      expect(json.getString('r')).assertEqual('CELL')
    })

    it('networkState=4G → r=CELL', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makePageEvent(), '4G'))
      expect(json.getString('r')).assertEqual('CELL')
    })

    it('networkState=UNKNOWN → r=UNKNOWN', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makePageEvent(), 'UNKNOWN'))
      expect(json.getString('r')).assertEqual('UNKNOWN')
    })

    it('networkState=空字符串 → r=NONE', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makePageEvent(), ''))
      expect(json.getString('r')).assertEqual('NONE')
    })
  })

  describe('Util_toSerializeByMeasurementProtocolV2_PAGE', () => {

    it('t 字段应为 page', 0, () => {
      let event: PageEventData = {
        eventType: 'PAGE',
        eventSequenceId: 2,
        deviceId: 'd',
        sessionId: 's',
        domain: 'com.x',
        timestamp: 0,
        userId: undefined,
        path: '/detail',
        query: 'id=1',
        title: 'Detail',
        referralPage: '/home',
        attributes: undefined
      }
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.getString('t')).assertEqual('page')
      expect(json.getString('p')).assertEqual('/detail')
      expect(json.getString('tl')).assertEqual('Detail')
    })
  })

  describe('Util_toSerializeByMeasurementProtocolV2_VISIT', () => {

    it('t 字段应为 vst，且包含设备信息字段', 0, () => {
      let event: VisitEventData = {
        eventType: 'VISIT',
        eventSequenceId: 1,
        deviceId: 'd',
        sessionId: 's',
        domain: 'com.x',
        timestamp: 0,
        userId: undefined,
        sdkVersion: '2.8.0',
        screenHeight: 1920,
        screenWidth: 1080,
        deviceBrand: 'HUAWEI',
        deviceModel: 'Mate60',
        platform: 'HarmonyOS',
        platformVersion: '5.0',
        appVersion: '1.0.0',
        appName: 'Demo',
        urlScheme: 'growing.xxx',
        language: 'zh',
        latitude: undefined,
        longitude: undefined
      }
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.getString('t')).assertEqual('vst')
      expect(json.getString('db')).assertEqual('HUAWEI')
      expect(json.getString('dm')).assertEqual('Mate60')
      expect(json.getNumber('sh')).assertEqual(1920)
      expect(json.getNumber('sw')).assertEqual(1080)
      expect(json.getString('os')).assertEqual('HarmonyOS')
      expect(json.getString('cv')).assertEqual('1.0.0')
    })
  })

  describe('Util_toSerializeByMeasurementProtocolV2_APP_CLOSED', () => {

    it('t 字段应为 cls', 0, () => {
      let event: AppClosedEventData = {
        eventType: 'APP_CLOSED',
        eventSequenceId: 5,
        deviceId: 'd',
        sessionId: 's',
        domain: 'com.x',
        timestamp: 0,
        userId: undefined,
        path: '/home'
      }
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.getString('t')).assertEqual('cls')
      expect(json.getString('p')).assertEqual('/home')
    })
  })

  // ─── VIEW_CLICK / VIEW_CHANGE (SaaS autotrack) ───────────────────────────

  describe('Util_toSerializeByMeasurementProtocolV2_VIEW_CLICK_CHANGE', () => {

    it('VIEW_CLICK → t 字段应为 clck', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.getString('t')).assertEqual('clck')
    })

    it('VIEW_CHANGE → t 字段应为 chng', 0, () => {
      let event = makeViewClickEvent()
      event.eventType = 'VIEW_CHANGE'
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.getString('t')).assertEqual('chng')
    })

    it('p 字段应等于 path', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.getString('p')).assertEqual('/home/detail')
    })

    it('ptm 字段应等于 pageShowTimestamp', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.getNumber('ptm')).assertEqual(1699999990000)
    })

    it('x 字段应等于 xpath', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.getString('x')).assertEqual('/Page/Button[0]')
    })

    it('textValue 非空 → v 字段应写入', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.getString('v')).assertEqual('Click Me')
    })

    it('textValue 为 undefined → v 字段不应出现', 0, () => {
      let event = makeViewClickEvent()
      event.textValue = undefined
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.hasKey('v')).assertFalse()
    })

    it('query 有值 → q 字段应写入', 0, () => {
      let event = makeViewClickEvent()
      event.query = 'tab=0'
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.getString('q')).assertEqual('tab=0')
    })

    it('query 为 undefined → q 字段不应出现', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.hasKey('q')).assertFalse()
    })

    it('hyperlink 有值 → h 字段应写入', 0, () => {
      let event = makeViewClickEvent()
      event.hyperlink = 'https://example.com/page'
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.getString('h')).assertEqual('https://example.com/page')
    })

    it('hyperlink 为 undefined → h 字段不应出现', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.hasKey('h')).assertFalse()
    })

    it('index 有值 → idx 字段应以字符串形式写入', 0, () => {
      let event = makeViewClickEvent()
      event.index = 3
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.getString('idx')).assertEqual('3')
    })

    it('index 为 undefined → idx 字段不应出现', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.hasKey('idx')).assertFalse()
    })

    it('VIEW_CLICK 在不同网络状态下均不应输出 r 字段', 0, () => {
      for (let networkState of ['WIFI', '4G']) {
        let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), networkState))
        expect(json.hasKey('r')).assertFalse()
      }
    })

    it('VIEW_CHANGE 在不同网络状态下均不应输出 r 字段', 0, () => {
      let event = makeViewClickEvent()
      event.eventType = 'VIEW_CHANGE'
      for (let networkState of ['WIFI', '4G']) {
        let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, networkState))
        expect(json.hasKey('r')).assertFalse()
      }
    })

    it('latitude/longitude 有值时 lat/lng 字段应写入', 0, () => {
      let event = makeViewClickEvent()
      event.latitude = 39.9
      event.longitude = 116.4
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(event, 'WIFI'))
      expect(json.hasKey('lat')).assertTrue()
      expect(json.hasKey('lng')).assertTrue()
    })

    it('latitude/longitude 为 undefined 时 lat/lng 字段不应出现', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.hasKey('lat')).assertFalse()
      expect(json.hasKey('lng')).assertFalse()
    })

    it('u/s/d 基础公共字段应正确写入', 0, () => {
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV2(makeViewClickEvent(), 'WIFI'))
      expect(json.getString('u')).assertEqual('dev-111')
      expect(json.getString('s')).assertEqual('sess-aaa')
      expect(json.getString('d')).assertEqual('com.example.app')
    })
  })

  // ─── toSerializeByMeasurementProtocolV3 ──────────────────────────────────

  describe('Util_toSerializeByMeasurementProtocolV3', () => {

    it('序列化结果不含 timezoneOffset 字段', 0, () => {
      let event: V3SimpleEventData = {
        eventType: 'CUSTOM',
        eventName: 'test',
        timezoneOffset: '+08:00'
      }
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV3(event))
      expect(json.hasKey('timezoneOffset')).assertFalse()
    })

    it('序列化结果不含 xcontent 字段（当 xcontent 存在时）', 0, () => {
      let event: V3ViewClickEventData = {
        eventType: 'VIEW_CLICK',
        xpath: '/Button[0]',
        xcontent: '/Button[0]/Image[0]'
      }
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV3(event))
      expect(json.hasKey('xcontent')).assertFalse()
      expect(json.getString('xpath')).assertEqual('/Button[0]')
    })

    it('xcontent 为 null 时不应被移除', 0, () => {
      let event: V3ViewClickEventData = {
        eventType: 'VIEW_CLICK',
        xpath: '/Button[0]',
        xcontent: null
      }
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV3(event))
      expect(json.hasKey('xcontent')).assertTrue()
    })

    it('其余字段应原样保留', 0, () => {
      let event: V3PurchaseEventData = {
        eventType: 'CUSTOM',
        eventName: 'purchase',
        eventSequenceId: 42
      }
      let json = new JsonParser(Util.toSerializeByMeasurementProtocolV3(event))
      expect(json.getString('eventType')).assertEqual('CUSTOM')
      expect(json.getString('eventName')).assertEqual('purchase')
      expect(json.getNumber('eventSequenceId')).assertEqual(42)
    })
  })

  describe('Util_isAttributesEqual', () => {

    it('均为空（含 undefined）视为相等', 0, () => {
      expect(Util.isAttributesEqual(undefined, undefined)).assertTrue()
      expect(Util.isAttributesEqual(undefined, {})).assertTrue()
    })

    it('键值完全一致视为相等，与键顺序无关', 0, () => {
      let a: AttributesType = { 'a': 1, 'b': 'x', 'c': [1, 2] }
      let b: AttributesType = { 'c': [1, 2], 'b': 'x', 'a': 1 }
      expect(Util.isAttributesEqual(a, b)).assertTrue()
    })

    it('值、数组元素或键数量不同视为不等', 0, () => {
      expect(Util.isAttributesEqual({ 'a': 1 }, { 'a': '1' })).assertFalse()
      expect(Util.isAttributesEqual({ 'a': [1, 2] }, { 'a': [2, 1] })).assertFalse()
      expect(Util.isAttributesEqual({ 'a': 1 }, { 'a': 1, 'b': 2 })).assertFalse()
      expect(Util.isAttributesEqual({ 'a': 1 }, { 'b': 1 })).assertFalse()
    })
  })
}
