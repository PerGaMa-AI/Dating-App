//
//  OnboardingViewModel.swift
//  AIDatingApp
//

import Foundation
import SwiftUI
import FirebaseFirestore
import FirebaseAuth

final class OnboardingViewModel: ObservableObject {
  // 表單與導航
  @Published var form: FormDef?
  @Published var currentId: String?

  // UI 狀態
  @Published var isBusy = false
  @Published var errorText: String?

  // 匿名 → Email/Password 連結（升級帳號）
  @Published var isLinking = false
  @Published var linkError: String?

  let formId = "onboarding_v1"
  private let service = OnboardingService.shared

  // MARK: - Bootstrap (從 Firestore 載入表單)

  /// 讀取 Firestore 上的表單文件 `forms/{formId}`，並解析成 `FormDef`
  func boot() async {
    // 1) 確保有登入（匿名也可以）
    if Auth.auth().currentUser == nil {
      _ = try? await Auth.auth().signInAnonymously()
    }

    var jsonData: Data? = nil

    do {
      let ref = Firestore.firestore().collection("forms").document(formId)
      let snap = try await ref.getDocument()

      guard snap.exists, let raw = snap.data() else {
        throw NSError(domain: "FormNotFound", code: 404,
                      userInfo: [NSLocalizedDescriptionKey: "Form document not found"])
      }

      // 除錯：列出頂層鍵與 steps 的實際型別
      print("📄 forms/\(formId) keys:", Array(raw.keys).sorted())
      if let stepsAny = raw["steps"] {
        print("📄 type(of: steps) =", type(of: stepsAny))
      }

      // 2) 將 Firestore 專屬型別遞迴轉成 JSON 可接受的型別
      let safeMap = makeJSONEncodable(raw)

      // 3) 序列化為 JSON Data（prettyPrinted 方便除錯）
      jsonData = try JSONSerialization.data(withJSONObject: safeMap, options: [.prettyPrinted])

      // （可選）把 JSON 字串印出來協助比對
      if let s = String(data: jsonData!, encoding: .utf8) {
        print("📦 FORMS JSON BEGIN\n\(s)\n📦 FORMS JSON END")
      }

      // 4) 先驗證確實是 JSON
      _ = try JSONSerialization.jsonObject(with: jsonData!, options: [])

      // 5) 解碼
      let decoder = JSONDecoder()
      let parsed = try decoder.decode(FormDef.self, from: jsonData!)

      await MainActor.run {
        self.form = parsed
        self.currentId = parsed.steps.first?.id
        self.errorText = nil
      }
    } catch {
      // 印出高資訊量錯誤（包含 keyNotFound / typeMismatch 等）
      printDecodingError(error, raw: jsonData)

      await MainActor.run {
        self.errorText = "Load form failed: \(error.localizedDescription)"
        // 避免白畫面：塞入 fallback steps
        if self.form == nil {
          let steps = self.fallbackSteps()
          self.form = FormDef(version: 1, title: "Fallback", locales: ["en"], steps: steps)
          self.currentId = steps.first?.id
        }
      }
    }
  }

  // MARK: - 導航 / 目前步驟

  func currentStep() -> StepDef? {
    guard let form, let id = currentId else { return nil }
    return form.steps.first(where: { $0.id == id })
  }

  private func goNext(from step: StepDef) {
    guard let form else { return }
    if let nxt = step.next, !nxt.isEmpty {
      currentId = nxt
      return
    }
    if let idx = form.steps.firstIndex(where: { $0.id == step.id }),
       idx + 1 < form.steps.count {
      currentId = form.steps[idx + 1].id
    } else {
      currentId = nil
    }
  }

  // MARK: - 寫入答案 / 完成流程

  /// 儲存一步答案（service 內含 ensureSignedIn）
  func submit(step: StepDef, answers: [String:Any]) async {
    guard !isBusy else { return }
    await MainActor.run { isBusy = true; errorText = nil }
    do {
      try await service.saveStep(formId: formId, stepId: step.id, answers: answers)
      await MainActor.run {
        isBusy = false
        goNext(from: step)
      }
    } catch {
      await MainActor.run {
        isBusy = false
        errorText = "Save failed: \(error.localizedDescription)"
      }
    }
  }

  /// 完成 Onboarding（回傳 chatId）
  func finish() async -> String? {
    guard !isBusy else { return nil }
    await MainActor.run { isBusy = true; errorText = nil }
    do {
      let chatId = try await service.finalize(formId: formId)
      await MainActor.run { isBusy = false }
      return chatId
    } catch {
      await MainActor.run {
        isBusy = false
        errorText = "Finalize failed: \(error.localizedDescription)"
      }
      return nil
    }
  }

  // MARK: - 匿名 → Email/Password 連結（保留原 UID 與資料）

  /// 將目前匿名使用者升級為 Email/Password 帳號（link，不更換 UID）
  @MainActor
  func linkAnonymousToEmail(email: String, password: String, reserve: Bool = false) {
    guard !isLinking else { return }
    linkError = nil
    isLinking = true

    Task {
      do {
        // 確保當前登入者存在（通常在 boot 已 signInAnonymously）
        if Auth.auth().currentUser == nil {
          _ = try? await Auth.auth().signInAnonymously()
        }

        if reserve {
          let cfc = CloudFunctionsClient()
          _ = try await cfc.reserveEmail(email)
        }

        try await AuthService.shared.upgradeAnonymousToEmail(email: email, password: password)

        await MainActor.run {
          self.isLinking = false
          self.linkError = nil
        }
      } catch {
        await MainActor.run {
          self.isLinking = false
          self.linkError = error.localizedDescription
        }
      }
    }
  }

  // MARK: - Helpers

  /// 出錯時使用的後備步驟，避免白畫面
  private func fallbackSteps() -> [StepDef] {
    return [
      StepDef(
        id: "intro",
        type: .intro,
        title: "Welcome",
        description: "Fallback steps.",
        question: nil,
        options: nil,
        placeholder: nil,
        required: nil,
        validation: nil,
        next: "finish",
        upload: nil,
        writeTo: nil
      ),
      StepDef(
        id: "finish",
        type: .finish,
        title: "All set!",
        description: nil,
        question: nil,
        options: nil,
        placeholder: nil,
        required: nil,
        validation: nil,
        next: nil,
        upload: nil,
        writeTo: nil
      )
    ]
  }

  /// 把 DecodingError 展開成可讀訊息（哪個 key / 型別出錯）
  private func printDecodingError(_ error: Error, raw: Data?) {
    switch error {
    case let DecodingError.keyNotFound(key, ctx):
      print("❌ keyNotFound:", key.stringValue, "at", ctx.codingPath.map(\.stringValue).joined(separator: "."), "-", ctx.debugDescription)
    case let DecodingError.typeMismatch(type, ctx):
      print("❌ typeMismatch:", type, "at", ctx.codingPath.map(\.stringValue).joined(separator: "."), "-", ctx.debugDescription)
    case let DecodingError.valueNotFound(val, ctx):
      print("❌ valueNotFound:", val, "at", ctx.codingPath.map(\.stringValue).joined(separator: "."), "-", ctx.debugDescription)
    case let DecodingError.dataCorrupted(ctx):
      print("❌ dataCorrupted at", ctx.codingPath.map(\.stringValue).joined(separator: "."), "-", ctx.debugDescription)
    default:
      print("❌ decode error:", error.localizedDescription)
    }
    if let raw, let s = String(data: raw, encoding: .utf8) {
      print("— RAW JSON BEGIN —\n\(s)\n— RAW JSON END —")
    }
  }

  /// 遞迴把 Firestore Map 轉成可被 JSONSerialization 接受的型別
  /// - Timestamp → epoch 秒（Double）
  /// - GeoPoint → { "lat": Double, "lng": Double }
  /// - DocumentReference → 路徑字串
  /// - Date → ISO8601 字串
  /// - 其餘未知型別 → `String(describing:)`
  private func makeJSONEncodable(_ any: Any) -> Any {
    // 基本標量
    if any is NSNull { return NSNull() }
    if let v = any as? String { return v }
    if let v = any as? Bool { return v }
    if let v = any as? Int { return v }
    if let v = any as? Int32 { return Int(v) }
    if let v = any as? Int64 { return Int(v) }
    if let v = any as? Double { return v }
    if let v = any as? Float { return Double(v) }

    // 日期
    if let v = any as? Date {
      let iso = ISO8601DateFormatter()
      return iso.string(from: v)
    }

    // Firestore 專屬
    if let ts = any as? Timestamp {
      return ts.dateValue().timeIntervalSince1970
    }
    if let gp = any as? GeoPoint {
      return ["lat": gp.latitude, "lng": gp.longitude]
    }
    if let dr = any as? DocumentReference {
      return dr.path
    }

    // 集合
    if let arr = any as? [Any] {
      return arr.map { makeJSONEncodable($0) }
    }
    if let dict = any as? [String: Any] {
      var out: [String: Any] = [:]
      for (k, v) in dict {
        out[k] = makeJSONEncodable(v)
      }
      return out
    }
    if let nsDict = any as? NSDictionary {
      var out: [String: Any] = [:]
      nsDict.forEach { kv in
        if let (k, v) = kv as? (String, Any) {
          out[k] = makeJSONEncodable(v)
        }
      }
      return out
    }
    if let nsArr = any as? NSArray {
      return nsArr.map { makeJSONEncodable($0) }
    }

    // 兜底：未知型別轉字串避免 JSONSerialization 崩潰
    return String(describing: any)
  }
}

