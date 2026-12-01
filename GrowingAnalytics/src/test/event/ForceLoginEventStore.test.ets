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
import { describe, expect, it } from '@ohos/hypium'
import { PendingEventIdentity, prepareEventBucket } from '../../main/ets/components/event/ForceLoginEventStore'
import { EVENTS_COLUMN_FORCE_LOGIN_PENDING } from '../../main/ets/components/utils/Constants'

export default function forceLoginEventStoreTests() {
  describe('ForceLoginEventStore', () => {
    it('等待在途待确认事件入库，并让并发发送共用一次身份更新', 0, async () => {
      let finishInsert: () => void = () => {}
      const insert = new Promise<void>((resolve) => {
        finishInsert = resolve
      })
      let startRewrite: () => void = () => {}
      const rewriteStarted = new Promise<void>((resolve) => {
        startRewrite = resolve
      })
      let finishRewrite: () => void = () => {}
      const commit = new Promise<void>((resolve) => {
        finishRewrite = resolve
      })
      const writtenIds: string[] = []
      const identity = new PendingEventIdentity(async (deviceId: string) => {
        writtenIds.push(deviceId)
        startRewrite()
        await commit
      })
      const pendingInsert = identity.awaitInsert(insert, true)
      const confirmation = identity.confirm('visitor-A')
      let confirmedBeforeCommit = false
      const concurrentConfirmation = identity.waitForConfirmation().then((confirmed: boolean) => {
        confirmedBeforeCommit = confirmed
        return confirmed
      })
      await Promise.resolve()
      const writesBeforeInsert = writtenIds.length
      finishInsert()
      await pendingInsert
      await rewriteStarted
      const completedBeforeCommit = confirmedBeforeCommit
      finishRewrite()

      expect(await confirmation).assertTrue()
      expect(await concurrentConfirmation).assertTrue()
      expect(writesBeforeInsert).assertEqual(0)
      expect(completedBeforeCommit).assertFalse()
      expect(writtenIds.join(',')).assertEqual('visitor-A')
    })

    it('更新失败时保留本次 ID，下一次发送可重新更新', 0, async () => {
      const writtenIds: string[] = []
      const identity = new PendingEventIdentity(async (deviceId: string) => {
        writtenIds.push(deviceId)
        if (writtenIds.length === 1) {
          throw new Error('Database temporarily busy')
        }
      })

      expect(await identity.confirm('visitor-A')).assertFalse()
      expect(await identity.waitForConfirmation()).assertTrue()
      expect(await identity.waitForConfirmation()).assertTrue()
      expect(writtenIds.join(',')).assertEqual('visitor-A,visitor-A')
    })

    it('晚入库的待确认事件以首次确认的 ID 插入', 0, () => {
      const bucket: relationalStore.ValuesBucket = {
        'EVENT_UUID': 'event-before-identify',
        'DATA': '{"deviceId":"generated","sessionId":"session-A"}'
      }
      bucket[EVENTS_COLUMN_FORCE_LOGIN_PENDING] = 1

      const identified = prepareEventBucket(bucket, true, 'visitor-A')
      const afterRestart = prepareEventBucket(identified, true, 'visitor-B')

      expect(afterRestart['EVENT_UUID']).assertEqual('event-before-identify')
      expect(afterRestart['DATA']).assertEqual('{"deviceId":"visitor-A","sessionId":"session-A"}')
      expect(afterRestart[EVENTS_COLUMN_FORCE_LOGIN_PENDING] === undefined).assertTrue()
      expect(bucket[EVENTS_COLUMN_FORCE_LOGIN_PENDING]).assertEqual(1)
    })

    it('旧库缺列时，待确认事件仍能生成可写入的记录', 0, () => {
      const bucket: relationalStore.ValuesBucket = { 'DATA': '{"deviceId":"generated"}' }
      bucket[EVENTS_COLUMN_FORCE_LOGIN_PENDING] = 1

      const beforeIdentify = prepareEventBucket(bucket, false, '')
      const afterIdentify = prepareEventBucket(bucket, false, 'visitor-A')

      expect(beforeIdentify['DATA']).assertEqual('{"deviceId":"generated"}')
      expect(beforeIdentify[EVENTS_COLUMN_FORCE_LOGIN_PENDING] === undefined).assertTrue()
      expect(afterIdentify['DATA']).assertEqual('{"deviceId":"visitor-A"}')
      expect(afterIdentify[EVENTS_COLUMN_FORCE_LOGIN_PENDING] === undefined).assertTrue()
    })

    it('同一有效设备 ID 重复 confirm 共用已完成结果，关闭强制登录时可确认遗留事件', 0, async () => {
      const writtenIds: string[] = []
      const identity = new PendingEventIdentity(async (deviceId: string) => {
        writtenIds.push(deviceId)
      })

      expect(await identity.confirm('generated-device')).assertTrue()
      expect(await identity.confirm('generated-device')).assertTrue()
      expect(writtenIds.join(',')).assertEqual('generated-device')
    })
  })
}
