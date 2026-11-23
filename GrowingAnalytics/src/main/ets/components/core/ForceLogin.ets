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

// @doc-impl UserIdentifier.md

import GrowingContext from './Context'
import DeviceInfo from './DeviceInfo'
import { ConfigMode } from '../interfaces/GrowingConfig'
import { PREFERENCE_IDENTIFY_DEVICE_ID } from '../utils/Constants'
import { LogUtil } from '../utils/LogUtil'
import SharedPreferences from '../utils/SharedPreferences'

// 与 Web SDK identify 一致：超出部分截断而非拒绝
const IDENTIFY_DEVICE_ID_MAX_LENGTH = 1000

export default class ForceLogin {
  private static identifiedDeviceId: string = ''
  private static unlocked: boolean = false

  static init() {
    ForceLogin.identifiedDeviceId = SharedPreferences.getValue(PREFERENCE_IDENTIFY_DEVICE_ID, '') as string
    ForceLogin.unlocked = false
  }

  /**
   * 强制登录是否生效
   *
   * 与 Web SDK 一致，仅由主 Tracker 配置决定：主 Tracker 为 NewSaaS 且开启 forceLogin 时，
   * 所有 NewSaaS Tracker（含子 Tracker）统一阻塞并由主入口 identify 统一解锁；子 Tracker 自身的 forceLogin 不生效。
   */
  static isEnabled(): boolean {
    let main = GrowingContext.getDefaultContext()
    return main != undefined && main.config.mode == ConfigMode.NewSaaS && main.config.forceLogin
  }

  static identify(deviceId: string): boolean {
    if (!ForceLogin.isEnabled() || ForceLogin.unlocked) {
      LogUtil.info(() => 'Failed to identify, only available once when NewSaaS forceLogin is enabled')
      return false
    }
    // 与 Web SDK 校验规则一致：非空字符串即有效，不去除首尾空白，超过 1000 字符截断
    if (!deviceId) {
      LogUtil.info(() => 'Failed to identify, deviceId is empty')
      return false
    }

    let identifiedDeviceId = ForceLogin.truncateDeviceId(deviceId)
    ForceLogin.identifiedDeviceId = identifiedDeviceId
    ForceLogin.unlocked = true
    SharedPreferences.put(PREFERENCE_IDENTIFY_DEVICE_ID, identifiedDeviceId)
    LogUtil.info(() => 'Identify deviceId for all NewSaaS trackers')
    return true
  }

  /**
   * 超过 1000 个 UTF-16 单元时截断；第 1000 个单元是代理对的高位时在其前截断，
   * 不拆开 emoji 等代理对字符，避免产生孤立代理项导致 JSON/Protobuf 编码异常
   */
  static truncateDeviceId(deviceId: string): string {
    if (deviceId.length <= IDENTIFY_DEVICE_ID_MAX_LENGTH) {
      return deviceId
    }
    let end = IDENTIFY_DEVICE_ID_MAX_LENGTH
    let code = deviceId.charCodeAt(end - 1)
    if (code >= 0xD800 && code <= 0xDBFF) {
      end--
    }
    return deviceId.slice(0, end)
  }

  static canSend(context: GrowingContext): boolean {
    return context.config.mode != ConfigMode.NewSaaS || !ForceLogin.isEnabled() || ForceLogin.unlocked
  }

  /**
   * 当前有效设备 ID：NewSaaS 优先使用已持久化的访问用户 ID，否则使用自动生成的设备 ID
   */
  static getDeviceId(context: GrowingContext): string {
    if (context.config.mode == ConfigMode.NewSaaS && ForceLogin.identifiedDeviceId.length > 0) {
      return ForceLogin.identifiedDeviceId
    }
    return DeviceInfo.deviceId
  }

  /**
   * 事件是否等待首次有效 identify 确认 deviceId
   *
   * 强制登录未解锁时构建的 NewSaaS 事件入库时带待替换标志（数据库独立列，不写入事件数据）；
   * canSend 对 SaaS/CDP 恒为 true，标志只会出现在 NewSaaS 事件中。
   */
  static isPending(context: GrowingContext): boolean {
    return !ForceLogin.canSend(context)
  }

  /**
   * 构建事件时使用的设备 ID
   *
   * 待确认事件先使用自动生成的设备 ID。首次有效 identify 将确认后的 ID 写入带标志的事件。
   */
  static getEventDeviceId(context: GrowingContext): string {
    if (ForceLogin.isPending(context)) {
      return DeviceInfo.deviceId
    }
    return ForceLogin.getDeviceId(context)
  }

  /**
   * 关闭强制登录后仍有待确认事件时，发送副本使用的 deviceId
   */
  static getPendingReplacement(context: GrowingContext): string {
    if (context.config.mode != ConfigMode.NewSaaS) {
      return ''
    }
    return ForceLogin.getDeviceId(context)
  }

  static _reset() {
    ForceLogin.identifiedDeviceId = ''
    ForceLogin.unlocked = false
  }
}
