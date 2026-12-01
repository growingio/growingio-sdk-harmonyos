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

import relationalStore from '@ohos.data.relationalStore'
import { EVENTS_COLUMN_FORCE_LOGIN_PENDING } from '../utils/Constants'
import { LogUtil } from '../utils/LogUtil'

interface EventDeviceId {
  deviceId: string
}

export class PendingEventIdentity {
  private identifiedDeviceId: string = ''
  private readonly rewrite: (deviceId: string) => Promise<void>
  private confirmation: Promise<boolean> | undefined
  private pendingInserts: Set<Promise<void>> = new Set()

  constructor(rewrite: (deviceId: string) => Promise<void>) {
    this.rewrite = rewrite
  }

  get deviceId(): string {
    return this.identifiedDeviceId
  }

  confirm(deviceId: string): Promise<boolean> {
    if (deviceId.length === 0) {
      return Promise.resolve(true)
    }
    if (this.identifiedDeviceId !== deviceId) {
      this.identifiedDeviceId = deviceId
      this.confirmation = undefined
    }
    return this.waitForConfirmation()
  }

  waitForConfirmation(): Promise<boolean> {
    if (this.deviceId.length === 0) {
      return Promise.resolve(true)
    }
    if (!this.confirmation) {
      this.confirmation = this.rewriteAfterPendingInserts()
    }
    return this.confirmation
  }

  _reset(): void {
    this.identifiedDeviceId = ''
    this.confirmation = undefined
    this.pendingInserts.clear()
  }

  async awaitInsert<T>(insert: Promise<T>, isPending: boolean): Promise<void> {
    if (!isPending) {
      await insert
      return
    }
    const pendingInsert = insert.then(() => {})
    this.pendingInserts.add(pendingInsert)
    try {
      await pendingInsert
    } finally {
      this.pendingInserts.delete(pendingInsert)
    }
  }

  private async rewriteAfterPendingInserts(): Promise<boolean> {
    try {
      // identify 后才提交的待确认事件会直接携带确认后的 ID 入库。
      await Promise.allSettled(Array.from(this.pendingInserts))
      await this.rewrite(this.deviceId)
      return true
    } catch (e) {
      this.confirmation = undefined
      LogUtil.error(() => 'Failed to update pending event device IDs. code = ' + e.code + ', message = ' + e.message)
      return false
    }
  }
}

export function prepareEventBucket(
  bucket: relationalStore.ValuesBucket,
  pendingColumnReady: boolean,
  deviceId: string
): relationalStore.ValuesBucket {
  if (bucket[EVENTS_COLUMN_FORCE_LOGIN_PENDING] !== 1 || (pendingColumnReady && deviceId.length === 0)) {
    return bucket
  }
  const prepared: relationalStore.ValuesBucket = {}
  Object.keys(bucket).forEach((key: string) => {
    if (key !== EVENTS_COLUMN_FORCE_LOGIN_PENDING) {
      prepared[key] = bucket[key]
    }
  })
  if (deviceId.length > 0) {
    try {
      const data = JSON.parse(bucket['DATA'] as string) as EventDeviceId
      data.deviceId = deviceId
      prepared['DATA'] = JSON.stringify(data)
    } catch (e) {
      LogUtil.error(() => 'Failed to rewrite pending event deviceId: ' + e.message)
    }
  }
  return prepared
}

export async function hasPendingForceLoginEvents(
  store: relationalStore.RdbStore,
  tableName: string
): Promise<boolean> {
  if (!await hasForceLoginPendingColumn(store, tableName)) {
    return false
  }
  const result = await store.querySql(
    'SELECT 1 FROM ' + tableName + ' WHERE ' + EVENTS_COLUMN_FORCE_LOGIN_PENDING + ' = 1 LIMIT 1'
  )
  try {
    return result.goToNextRow()
  } finally {
    result.close()
  }
}

export async function hasForceLoginPendingColumn(
  store: relationalStore.RdbStore,
  tableName: string
): Promise<boolean> {
  const result = await store.querySql('PRAGMA table_info(' + tableName + ')')
  try {
    while (result.goToNextRow()) {
      if (result.getString(result.getColumnIndex('name')) === EVENTS_COLUMN_FORCE_LOGIN_PENDING) {
        return true
      }
    }
    return false
  } finally {
    result.close()
  }
}
