//
//  CloudFunctionsClient.swift
//  AIDatingApp
//

import Foundation
import FirebaseFunctions

/// 讓所有 Cloud Functions 呼叫集中管理，並把非 Sendable 的物件封裝起來
actor CloudFunctionsClient {

  // ✅ 依你的專案地區調整
  private let functions = Functions.functions(region: "us-central1")

  // MARK: - Public DTOs

  struct ReserveEmailResult: Codable, Sendable {
    let reserved: Bool
    /// 當這個 email 的保留記錄已經是呼叫者本人建立時，雲端可能會回傳 alreadyOwned = true
    let alreadyOwned: Bool?
  }

  // MARK: - Helpers

  /// 通用 callable：傳入 function 名稱與 payload，回傳 Decodable
  private func call<T: Decodable>(_ name: String, data: [String: Any]) async throws -> T {
    let res = try await functions.httpsCallable(name).call(data)
    return try decode(res.data, as: T.self)
  }

  /// 把 Any 轉成 JSON 再解碼成 Decodable（避免在 actor 之外傳遞非 Sendable 類型）
  private func decode<T: Decodable>(_ any: Any, as type: T.Type) throws -> T {
    // 允許 dictionary 或 array 兩種情況
    if JSONSerialization.isValidJSONObject(any) {
      let raw = try JSONSerialization.data(withJSONObject: any, options: [])
      return try JSONDecoder().decode(T.self, from: raw)
    } else if let str = any as? String, let data = str.data(using: .utf8) {
      return try JSONDecoder().decode(T.self, from: data)
    } else {
      // 若你常回傳簡單字串/數字，可在這裡加更多轉換邏輯
      throw NSError(domain: "CloudFunctionsClient",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Unexpected response format for \(T.self)"])
    }
  }

  // MARK: - Functions

  /// 建立/取得使用者的 AI Chat，回傳 chatId（可能為 nil）
  func startUserAIChat() async throws -> String? {
    let res: [String: String?] = try await call("startUserAIChat", data: [:])
    return res["chatId"] ?? nil
  }

  /// 更新/建立 Persona 設定
  func upsertPersona(mbti: String, basePrompt: String) async throws {
    // 不需要回傳值就用 Void 佔位
    let _: [String: String]? = try await call("upsertPersona", data: [
      "mbti": mbti,
      "basePrompt": basePrompt
    ])
  }

  /// （可選）預約/檢查 email 唯一性，用於在「link 匿名帳號 → Email/Password」前先保留 email
  /// - Returns: `ReserveEmailResult` 包含 reserved / alreadyOwned
  func reserveEmail(_ email: String) async throws -> ReserveEmailResult {
    let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
    return try await call("reserveEmail", data: ["email": trimmed])
  }
}

