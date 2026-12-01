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

import relationalStore from '@ohos.data.relationalStore'
import emitter from '@ohos.events.emitter'
import taskpool from '@ohos.taskpool'

import EventPersistence from './EventPersistence'
import {
  hasForceLoginPendingColumn,
  hasPendingForceLoginEvents,
  PendingEventIdentity,
  prepareEventBucket
} from './ForceLoginEventStore'
import GrowingContext from '../core/Context'
import ForceLogin from '../core/ForceLogin'
import { ConfigMode } from '../interfaces/GrowingConfig'
import { DATABASE_NAME, EMIT_EVENT_DATABASE_FLUSH, EVENTS_COLUMN_FORCE_LOGIN_PENDING } from '../utils/Constants'
import { LogUtil } from '../utils/LogUtil'
import Util from '../utils/Util'

export default class EventDatabase {
  static store: relationalStore.RdbStore
  static context: Context
  static eventsCache: relationalStore.ValuesBucket[] = []
  static tableName: string = 'EVENTS'
  // 强制登录待替换列是否可写（仅用于写入）；补列失败时不写该列，避免整条插入失败
  static forceLoginPendingColumnReady: boolean = false
  private static initialization: Promise<void> | undefined
  private static readonly pendingIdentity = new PendingEventIdentity(
    (deviceId: string): Promise<void> => EventDatabase.updatePendingDeviceIds(deviceId)
  )

  static initDatabase(context: Context): Promise<void> {
    EventDatabase.initialization = EventDatabase.openDatabase(context)
    return EventDatabase.initialization
  }

  private static async openDatabase(context: Context): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: DATABASE_NAME + '.db',
      securityLevel: relationalStore.SecurityLevel.S1,
      encrypt: true
    }

    const SQL_CREATE_TABLE = 'CREATE TABLE IF NOT EXISTS '
      + EventDatabase.tableName + '('
      + 'ID INTEGER PRIMARY KEY AUTOINCREMENT, '
      + 'EVENT_UUID TEXT NOT NULL, '
      + 'DATA TEXT NOT NULL, '
      + 'TYPE TEXT NOT NULL, '
      + 'CREATE_AT INTEGER NOT NULL, '
      + 'ACCOUNT_ID TEXT NOT NULL, '
      + 'DATASOURCE_ID TEXT NOT NULL, '
      + 'SDK_VERSION TEXT NOT NULL, '
      + EVENTS_COLUMN_FORCE_LOGIN_PENDING + ' INTEGER NOT NULL DEFAULT 0)'

    let appContext = context.getApplicationContext()
    EventDatabase.context = appContext

    try {
      let store = await relationalStore.getRdbStore(appContext, config)
      await store.executeSql(SQL_CREATE_TABLE)
      EventDatabase.forceLoginPendingColumnReady = await EventDatabase.ensureForceLoginPendingColumn(store)
      await EventDatabase.cleanExpiredEventIfNeeded(store)
      EventDatabase.store = store
      await EventDatabase.flushCacheIfNeeded()
    } catch (e) {
      LogUtil.error(() => "Failed to create database. code = " + e.code + ", message = " + e.message)
    }
  }

  /**
   * 老版本创建的表没有强制登录待替换列，补充该列。
   * 列默认值为 0：老版本 SDK（降级后）写入的行不带该列，按普通事件处理；
   * 老版本 SDK 读取时忽略该列，待替换事件按自动生成的设备 ID 原样上报。
   */
  static async ensureForceLoginPendingColumn(store: relationalStore.RdbStore): Promise<boolean> {
    try {
      if (!await hasForceLoginPendingColumn(store, EventDatabase.tableName)) {
        await store.executeSql('ALTER TABLE ' + EventDatabase.tableName
          + ' ADD COLUMN ' + EVENTS_COLUMN_FORCE_LOGIN_PENDING + ' INTEGER NOT NULL DEFAULT 0')
      }
      return true
    } catch (e) {
      let message = String(e.message)
      if (message.indexOf('duplicate column') >= 0) {
        // 列已存在（检测结果不准确时的兜底）
        return true
      }
      LogUtil.error(() => "Failed to add force login pending column. code = " + e.code + ", message = " + message)
      return false
    }
  }

  static identifyPendingEvents(deviceId: string): Promise<boolean> {
    return EventDatabase.pendingIdentity.confirm(deviceId)
  }

  private static async updatePendingDeviceIds(deviceId: string): Promise<void> {
    await EventDatabase.initialization
    await taskpool.execute(
      updatePendingDeviceIdsTask, EventDatabase.tableName, EventDatabase.context, DATABASE_NAME, deviceId
    )
  }

  private static async insertBatch(events: relationalStore.ValuesBucket[], deviceId: string): Promise<void> {
    const isPending = deviceId.length === 0 && events.some(bucket => bucket[EVENTS_COLUMN_FORCE_LOGIN_PENDING] === 1)
    const insert = taskpool.execute(
      batchInsertTask, EventDatabase.tableName, events, EventDatabase.context, DATABASE_NAME,
      EventDatabase.forceLoginPendingColumnReady, deviceId
    )
    await EventDatabase.pendingIdentity.awaitInsert(insert, isPending)
  }

  static async flushCacheIfNeeded() {
    if (!EventDatabase.store) {
      return
    }

    if (EventDatabase.eventsCache.length == 0) {
      return
    }

    try {
      let events = EventDatabase.eventsCache
      EventDatabase.eventsCache = []
      const deviceId = EventDatabase.pendingIdentity.deviceId
      const pendingColumnReady = EventDatabase.forceLoginPendingColumnReady
      await EventDatabase.insertBatch(events, deviceId)
      LogUtil.info(() => 'Write events that were created before database initialization to disk = '
        + JSON.stringify(
        JSON.parse('[' + events.map((e: relationalStore.ValuesBucket) => {
          const prepared = prepareEventBucket(e, pendingColumnReady, deviceId)
          return prepared['DATA'] as string
        }).join(',') + ']'), null, 4))
      emitter.emit(EMIT_EVENT_DATABASE_FLUSH)
    } catch (e) {
      LogUtil.error(() => "Failed to write cached events to disk. code = " + e.code + ", message = " + e.message)
    }
  }

  static async writeEvent(event: EventPersistence) {
    const valueBucket: relationalStore.ValuesBucket = {
      'EVENT_UUID': event.uuid,
      'DATA': event.data,
      'TYPE': event.eventType,
      'CREATE_AT': Date.now(),
      'SDK_VERSION': event.sdkVersion,
      'ACCOUNT_ID': event.accountId,
      'DATASOURCE_ID': event.dataSourceId
    }
    if (event.forceLoginPending) {
      valueBucket[EVENTS_COLUMN_FORCE_LOGIN_PENDING] = 1
    }

    if (!EventDatabase.store) {
      EventDatabase.eventsCache.push(valueBucket)
      return
    }

    try {
      await EventDatabase.flushCacheIfNeeded()
      const deviceId = EventDatabase.pendingIdentity.deviceId
      const bucket = prepareEventBucket(valueBucket, EventDatabase.forceLoginPendingColumnReady, deviceId)
      const insert = EventDatabase.store.insert(EventDatabase.tableName, bucket)
      await EventDatabase.pendingIdentity.awaitInsert(insert, event.forceLoginPending && deviceId.length === 0)
      LogUtil.info(() => 'Write event to disk = ' + JSON.stringify(JSON.parse(bucket['DATA'] as string), null, 4))
    } catch (e) {
      LogUtil.error(() => "Failed to write event to disk. code = " + e.code + ", message = " + e.message)
    }
  }

  static async getEventsByCount(
    count: number,
    size: number,
    context: GrowingContext,
    eventTypes?: string[]
  ): Promise<EventPersistence[]> {
    // 与 removeEvents 保持一致：数据库未就绪时不读取。
    // 否则冷启动时可读到上次残留的事件并上报成功，但 removeEvents 因 store 未就绪无法删除，
    // 待数据库初始化完成后同一批事件会被再次上报。
    if (!EventDatabase.store) {
      return []
    }

    try {
      if (context.config.mode === ConfigMode.NewSaaS) {
        if (!ForceLogin.canSend(context)) {
          return []
        }
        // 统一在读取批次前将待确认记录（含关闭 forceLogin 后残留的记录）落盘确认为当前有效 ID
        if (!await EventDatabase.pendingIdentity.confirm(ForceLogin.getDeviceId(context))) {
          return []
        }
      }
      const events = await taskpool.execute(
        queryEventsTask,
        EventDatabase.tableName,
        count,
        size,
        context.config.accountId,
        context.config.dataSourceId,
        EventDatabase.context,
        DATABASE_NAME,
        eventTypes
      ) as EventPersistence[]

      if (events.length > 0) {
        LogUtil.info(() => `Retrieved ${events.length} events from disk in background thread`)
      }
      return events
    } catch (e) {
      LogUtil.error(() => "Failed to get events from disk. code = " + e.code + ", message = " + e.message)
      return []
    }
  }

  static async removeEvents(events: EventPersistence[]) {
    if (events.length === 0) {
      return
    }

    if (!EventDatabase.store || !EventDatabase.context) {
      // 不能静默返回：调用方会误以为事件已删除（并通知插件 onEventsRemoveFromDisk）
      throw new Error('Database is not initialized, events are not removed')
    }

    try {
      const uuids: string[] = []
      for (const event of events) {
        uuids.push(event.uuid)
      }
      
      await taskpool.execute(batchDeleteTask, EventDatabase.tableName, uuids, EventDatabase.context, DATABASE_NAME)
      LogUtil.info(() => `Batch deleted ${events.length} events from disk in background thread`)
    } catch (e) {
      LogUtil.error(() => "Failed to batch remove events from disk. code = " + e.code + ", message = " + e.message)
    }
  }

  static async countOfEvents(context: GrowingContext, eventTypes?: string[]): Promise<number> {
    if (!EventDatabase.store) {
      return 0
    }

    let count = 0
    try {
      let predicates = new relationalStore.RdbPredicates(EventDatabase.tableName)
      if (eventTypes && eventTypes.length > 0) {
        predicates.in('TYPE', eventTypes)
      }
      predicates.equalTo('ACCOUNT_ID', context.config.accountId)
      predicates.equalTo('DATASOURCE_ID', context.config.dataSourceId)
      let r = await EventDatabase.store.query(predicates)
      count = r.rowCount
      r.close()
    } catch (e) {
      LogUtil.error(() => "Failed to get event count from disk. code = " + e.code + ", message = " + e.message)
    }

    return count
  }

  static async cleanExpiredEventIfNeeded(store: relationalStore.RdbStore) {
    if (!store) {
      return
    }

    let context = GrowingContext.getDefaultContext() as GrowingContext
    let daysAgo = Date.now() - context.config._dataValidityPeriod

    try {
      let predicates = new relationalStore.RdbPredicates(EventDatabase.tableName)
      predicates.lessThanOrEqualTo('CREATE_AT', daysAgo)
      await store.delete(predicates)
    } catch (e) {
      LogUtil.error(() => "Failed to clean expired event from disk. code = " + e.code + ", message = " + e.message)
    }
  }

  /** 仅供单元测试使用：重置静态状态，保证用例间相互隔离 */
  static _reset() {
    EventDatabase.eventsCache = []
    EventDatabase.forceLoginPendingColumnReady = false
    EventDatabase.initialization = undefined
    EventDatabase.pendingIdentity._reset()
  }
}

@Concurrent
async function updatePendingDeviceIdsTask(
  tableName: string,
  context: Context,
  dbName: string,
  deviceId: string
): Promise<void> {
  const config: relationalStore.StoreConfig = {
    name: dbName + '.db',
    securityLevel: relationalStore.SecurityLevel.S1,
    encrypt: true
  }
  const store = await relationalStore.getRdbStore(context, config)
  if (await hasPendingForceLoginEvents(store, tableName)) {
    const column = EVENTS_COLUMN_FORCE_LOGIN_PENDING
    await store.executeSql(
      'UPDATE ' + tableName
        + " SET DATA = CASE WHEN json_valid(DATA) THEN json_set(DATA, '$.deviceId', json(?)) ELSE DATA END, "
        + column + ' = 0 WHERE ' + column + ' = 1',
      [JSON.stringify(deviceId)]
    )
  }
}

@Concurrent
async function batchInsertTask(
  tableName: string, 
  events: relationalStore.ValuesBucket[],
  context: Context,
  dbName: string,
  pendingColumnReady: boolean,
  deviceId: string
): Promise<void> {
  if (events.length === 0) {
    return
  }

  const config: relationalStore.StoreConfig = {
    name: dbName + '.db',
    securityLevel: relationalStore.SecurityLevel.S1,
    encrypt: true
  }

  try {
    let store = await relationalStore.getRdbStore(context, config)
    const prepared = events.map((bucket: relationalStore.ValuesBucket) =>
      prepareEventBucket(bucket, pendingColumnReady, deviceId))
    await store.batchInsert(tableName, prepared)
  } catch (e) {
    LogUtil.error(() => "Failed to batch insert events. code = " + e.code + ", message = " + e.message)
    throw new Error(`Database insert failed: ${e.message}`)
  }
}

@Concurrent
async function batchDeleteTask(
  tableName: string, 
  uuids: string[],
  context: Context,
  dbName: string
): Promise<void> {
  if (uuids.length === 0) {
    return
  }

  const config: relationalStore.StoreConfig = {
    name: dbName + '.db',
    securityLevel: relationalStore.SecurityLevel.S1,
    encrypt: true
  }

  try {
    let store = await relationalStore.getRdbStore(context, config)
    let predicates = new relationalStore.RdbPredicates(tableName)
    predicates.in('EVENT_UUID', uuids)
    await store.delete(predicates)
  } catch (e) {
    LogUtil.error(() => "Failed to batch delete events. code = " + e.code + ", message = " + e.message)
    throw new Error(`Database delete failed: ${e.message}`)
  }
}

@Concurrent
async function queryEventsTask(
  tableName: string,
  count: number,
  size: number,
  accountId: string,
  dataSourceId: string,
  context: Context,
  dbName: string,
  eventTypes?: string[]
): Promise<EventPersistence[]> {
  const events: EventPersistence[] = []
  
  const config: relationalStore.StoreConfig = {
    name: dbName + '.db',
    securityLevel: relationalStore.SecurityLevel.S1,
    encrypt: true
  }

  try {
    let store = await relationalStore.getRdbStore(context, config)
    let predicates = new relationalStore.RdbPredicates(tableName)
    if (eventTypes && eventTypes.length > 0) {
      predicates.in('TYPE', eventTypes)
    }
    predicates.orderByAsc('CREATE_AT')
    predicates.equalTo('ACCOUNT_ID', accountId)
    predicates.equalTo('DATASOURCE_ID', dataSourceId)
    
    let eventsSize = 0
    let r = await store.query(predicates)
    while (r.goToNextRow() && events.length < count && eventsSize < size) {
      const uuid = r.getString(r.getColumnIndex('EVENT_UUID'))
      const data = r.getString(r.getColumnIndex('DATA'))
      const eventType = r.getString(r.getColumnIndex('TYPE'))
      const sdkVersion = r.getString(r.getColumnIndex('SDK_VERSION'))
      const accountId = r.getString(r.getColumnIndex('ACCOUNT_ID'))
      const dataSourceId = r.getString(r.getColumnIndex('DATASOURCE_ID'))
      let e = EventPersistence.fromDatabase(uuid, data, eventType, sdkVersion, accountId, dataSourceId)
      events.push(e)
      eventsSize += Util.sizeOfEventString(String(data))
    }
    r.close()
  } catch (e) {
    LogUtil.error(() => "Failed to query events from disk. code = " + e.code + ", message = " + e.message)
  }

  return events
}
