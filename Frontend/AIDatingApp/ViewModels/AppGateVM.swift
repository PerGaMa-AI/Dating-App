import Foundation
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class AppGateVM: ObservableObject {
  /// true = 顯示 Onboarding；false = 進入主畫面
  @Published var shouldShowOnboarding: Bool = true

  /// 可選：啟動時要自動打開的 chatId（例如 finalize 回傳）
  @Published var pinnedAIChatId: String?

  /// 從 Firestore 同步旗標（若你使用雲端旗標）
  func refresh() async {
    if Auth.auth().currentUser == nil {
      _ = try? await Auth.auth().signInAnonymously()
    }
    guard let uid = Auth.auth().currentUser?.uid else {
      shouldShowOnboarding = true
      return
    }
    do {
      let snap = try await Firestore.firestore()
        .collection("users").document(uid).getDocument()
      let done = (snap.data()?["onboardingCompleted"] as? Bool) ?? false
      shouldShowOnboarding = !done
    } catch {
      // 讀不到旗標就保守顯示 Onboarding
      shouldShowOnboarding = true
    }
  }

  /// 寫入完成旗標（不擋 UI）
  func markOnboardingCompleted() async {
    guard let uid = Auth.auth().currentUser?.uid else { return }
    do {
      try await Firestore.firestore()
        .collection("users").document(uid)
        .setData(["onboardingCompleted": true], merge: true)
    } catch {
      // 失敗就算了，不阻塞使用者
      print("markOnboardingCompleted error:", error.localizedDescription)
    }
  }
}

