//
//  AIDatingAppApp.swift
//  AIDatingApp
//

import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

@main
struct AIDatingAppApp: App {
  // ✅ 全域 gating 狀態（唯一實例）
  @StateObject private var gate = AppGateVM()

  init() {
    FirebaseApp.configure()

    // （可留作除錯）
    if let app = FirebaseApp.app() {
      let opt = app.options
      print("""
      🔎 Firebase config:
        projectID   = \(opt.projectID ?? "nil")
        googleAppID = \(opt.googleAppID)
        apiKey      = \(opt.apiKey)
        gcmSenderID = \(opt.gcmSenderID ?? "nil")
        bundleID    = \(Bundle.main.bundleIdentifier ?? "nil")
      """)
    } else {
      print("❌ FirebaseApp not configured")
    }

    if let user = Auth.auth().currentUser {
      print("🚀 Launch user UID: \(user.uid), isAnonymous: \(user.isAnonymous)")
    } else {
      print("🚀 Launch with no user")
    }
  }

  var body: some Scene {
    WindowGroup {
      RootGateView()
        .environmentObject(gate)              // ✅ 注入給整個 App 使用
        .task { await gate.refresh() }        // 可選：啟動時同步雲端旗標
    }
  }
}

