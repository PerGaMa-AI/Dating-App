//
//  AIDatingAppApp.swift
//  AIDatingApp
//

import SwiftUI
import FirebaseCore
import FirebaseAuth

@main
struct AIDatingAppApp: App {

    /// 將 Optional 字串安全轉為可列印字串
    private func opt(_ s: String?) -> String { s ?? "(nil)" }

    init() {
        // 手動找 GoogleService-Info.plist 並用它來 configure（避免找不到時直接崩潰）
        if let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let options = FirebaseOptions(contentsOfFile: path) {

            FirebaseApp.configure(options: options)

            #if DEBUG
            let projectIDStr   = opt(options.projectID)             // projectID: String?
            let gcmSenderIDStr = opt(options.gcmSenderID)           // gcmSenderID: String?
            let bundleIDStr    = opt(Bundle.main.bundleIdentifier)  // bundle id: String?

            print("""
            ✅ Firebase configured (manual)
              projectID   = \(projectIDStr)
              googleAppID = \(options.googleAppID)
              apiKey      = \(String(describing: options.apiKey))
              gcmSenderID = \(gcmSenderIDStr)
              bundleID    = \(bundleIDStr)
              plistPath   = \(path)
            """)
            #endif

        } else {
            #if DEBUG
            print("❌ GoogleService-Info.plist NOT FOUND in main bundle")
            let allPlists = Bundle.main.paths(forResourcesOfType: "plist", inDirectory: nil)
            print("🔎 Bundle plist files (\(allPlists.count)):")
            allPlists.forEach { print(" - \($0)") }
            print("""
            👉 檢查：
              • 檔名必須精確：GoogleService-Info.plist（I 大寫）
              • 加入時要選「Create groups（黃色）」不是 folder reference（藍色）
              • File Inspector → Target Membership 勾 AIDatingApp（App target）
              • Target → Build Phases → Copy Bundle Resources 裡要看得到它
            """)
            #endif
            // 若真的找不到，就先不 configure（避免即時崩潰）；之後任何用到 Firebase 的地方會報錯，先用來定位問題
        }

        // 匿名登入（Onboarding / 讀表單會用到）
        if Auth.auth().currentUser == nil {
            Auth.auth().signInAnonymously { result, error in
                #if DEBUG
                if let error = error {
                    print("❌ Anonymous sign-in failed: \(error)")
                } else {
                    let uid = result?.user.uid ?? "nil"  // 明確解包，避免 Optional 插值警告
                    print("✅ Signed in as: \(uid)")
                }
                #endif
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootGateView()
        }
    }
}

