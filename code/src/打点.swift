import Foundation
import os

// ============================================================================
// 【速度打点】—— 以后卡了，直接从 log 里看时间花在哪
// ============================================================================
// 正常快的时候只留一行总时间；单步超过 300ms 才单独打一条，不刷屏。
//
// 怎么抓：
//   * Console.app：选这台 iPhone -> 搜 subsystem cn.isuyu.keyios（category 速度）
//   * 开发包直连：环境变量 KEYIOS_打点=1，然后
//       xcrun devicectl device process launch --device <UDID> --console \
//         -e '{"KEYIOS_打点":"1"}' cn.isuyu.keyios
//     会同时 print，--console 直接看到。
//
// 分步的详细测速（每一步单独计时、可测 iCloud 冷读）见 code/demo研究/测速.swift。
// ============================================================================

enum 打点 {

  private static let 日志 = Logger(subsystem: "cn.isuyu.keyios", category: "速度")

  private static let 打印开启 =
    ProcessInfo.processInfo.environment["KEYIOS_打点"] == "1"

  static func 记(_ 文: String) {
    日志.notice("\(文, privacy: .public)")
    if 打印开启 {
      print("[速度] " + 文)
      fflush(stdout)
    }
  }

  /// 从 起 到现在多少毫秒
  static func 毫秒(_ 起: Date) -> Double {
    Date().timeIntervalSince(起) * 1000
  }

  /// 慢才记；快的单步不留日志。返回毫秒数，方便拼进汇总行。
  @discardableResult
  static func 慢(_ 名: String, _ 起: Date, 门槛: TimeInterval = 0.3) -> Double {
    let 耗时 = 毫秒(起)
    if 耗时 >= 门槛 * 1000 {
      记(String(format: "%@ 慢: %.0f ms", 名, 耗时))
    }
    return 耗时
  }
}
