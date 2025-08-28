//  OnboardingViewModel.swift
//  AIDatingApp

import Foundation
import SwiftUI
import FirebaseFirestore
import FirebaseAuth

final class OnboardingViewModel: ObservableObject {
  @Published var form: FormDef?
  @Published var currentId: String?
  @Published var isBusy = false
  @Published var errorText: String?

  // 🔽 新增：用於「匿名 → Email/Password 連結」流程的 UI 狀態
  @Published var isLinking = false
  @Published var linkError: String?

  let formId = "onboarding_v1"
  private let service = OnboardingService.shared

  // 讀取 Firestore 上的表單
  func boot() async {
    if Auth.auth().currentUser == nil {
      _ = try? await Auth.auth().signInAnonymously()
    }
    do {
      let db = Firestore.firestore()
      let snap = try await db.collection("forms").document(formId).getDocument()
      guard let data = snap.data() else { throw NSError(domain: "no_form", code: 1) }
      let raw = try JSONSerialization.data(withJSONObject: data, options: [])
      let f = try JSONDecoder().decode(FormDef.self, from: raw)

      await MainActor.run {
        self.form = f
        self.currentId = f.steps.first?.id
      }
    } catch {
      await MainActor.run { self.errorText = "Load form failed: \(error.localizedDescription)" }
    }
  }

  func currentStep() -> StepDef? {
    guard let form, let id = currentId else { return nil }
    return form.steps.first(where: { $0.id == id })
  }

  private func goNext(from step: StepDef) {
    guard let form else { return }
    if let nxt = step.next {
      currentId = nxt
    } else if let idx = form.steps.firstIndex(where: { $0.id == step.id }),
              idx + 1 < form.steps.count {
      currentId = form.steps[idx + 1].id
    } else {
      currentId = nil
    }
  }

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
  /// - Parameters:
  ///   - email: 使用者輸入的 email
  ///   - password: 使用者輸入的 password（至少 6 字元）
  ///   - reserve: 若你有部署 `reserveEmail`（Cloud Functions），可打開以先佔位避免撞名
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

        // 可選：先佔位 email，避免同時提交碰撞（需要你已部署 reserveEmail）
        if reserve {
          // 你可以直接透過 CloudFunctionsClient 呼叫
          let cfc = CloudFunctionsClient()
          _ = try await cfc.reserveEmail(email)
        }

        // 呼叫我們在 Services/Auth/AuthService.swift 實作的升級方法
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
}

