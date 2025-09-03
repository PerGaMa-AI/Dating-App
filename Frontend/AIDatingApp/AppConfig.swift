//
//  AppConfig.swift
//  AIDatingApp
//
//  Created by Tab Chao on 8/11/25.
//

import Foundation
import FirebaseCore

/// 全域 App 設定集中處
enum AppConfig {
    // === Networking / LLM ===
    /// 你的 Caddy 反代（Ollama 入口）
    static let ollamaBaseURL  = URL(string: "https://35.239.196.207.nip.io")!

    /// 若有自家後端（供 proxy / webhook 用）
    static let backendBaseURL = URL(string: "https://your-backend.example.com/")!

    // === Firebase Storage ===
    /// 從 FirebaseApp 的 options 讀取預設 Storage bucket（來自 GoogleService-Info.plist）
    static var storageBucket: String {
        FirebaseApp.app()?.options.storageBucket ?? ""
    }

    /// 照片上傳的預設路徑樣板（可在 Onboarding 內覆寫）
    static let defaultPhotoPath = "users/{uid}/photos/{uuid}.jpg"

    // === Utilities ===
    /// 若外部程式碼需要，確保先做過 Firebase 初始化
    static func configureFirebaseIfNeeded() {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
    }
}

