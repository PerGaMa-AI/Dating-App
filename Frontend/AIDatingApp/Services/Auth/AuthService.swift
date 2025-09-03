//  Services/Auth/AuthService.swift
//  AIDatingApp

import Foundation
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions

final class AuthService {

  static let shared = AuthService()
  private init() {}

  // MARK: - Helpers

  private func ensureAnonymousUser() throws -> User {
    if let u = Auth.auth().currentUser, u.isAnonymous { return u }
    throw NSError(domain: "Auth", code: 0, userInfo: [NSLocalizedDescriptionKey: "No anonymous user signed in"])
  }

  private func writeUserProvider(_ provider: String, user: User) async throws {
    try await Firestore.firestore()
      .collection("users")
      .document(user.uid)
      .setData([
        "signInProvider": provider,
        "updatedAt": FieldValue.serverTimestamp()
      ], merge: true)
  }

  // MARK: - Email/Password：匿名 → 正式（保留 uid）

  /// 可選：先預約/檢查 email 唯一性（對應雲端 callable "reserveEmail"）
  func tryReserveEmailIfNeeded(_ email: String, enabled: Bool = false) async throws {
    guard enabled else { return }
    let fn = Functions.functions()
    _ = try await fn.httpsCallable("reserveEmail").call(["email": email])
  }

  /// 將匿名帳號升級為 Email/Password，保留原 uid 與所有 Firestore 資料
  func upgradeAnonymousToEmail(email: String, password: String) async throws {
    let user = try ensureAnonymousUser()

    // 可選：若你在雲端做 email 佔位，先呼叫
    // try await tryReserveEmailIfNeeded(email, enabled: true)

    let credential = EmailAuthProvider.credential(withEmail: email, password: password)

    // link（保留 uid）
    let result = try await user.link(with: credential)

    // 發驗證信（非阻塞）
    result.user.sendEmailVerification(completion: { _ in })

    // 同步到 Firestore
    try await Firestore.firestore().collection("users").document(result.user.uid).setData([
      "email": email,
      "emailLower": email.lowercased(),
      "emailVerified": result.user.isEmailVerified,
      "updatedAt": FieldValue.serverTimestamp()
    ], merge: true)
  }
}

// MARK: - Apple 登入（僅在 iOS 編譯）
#if os(iOS)
import AuthenticationServices

extension AuthService {

  /// 使用 Apple 回傳的 idToken 與 rawNonce 建立 Firebase 憑證並 link（保留 UID）
  /// 若要在首次登入時寫入使用者姓名，可把 fullName 傳入；之後可傳 nil。
  @available(iOS 13.0, *)
  func upgradeAnonymousWithApple(idToken: String,
                                 rawNonce: String,
                                 fullName: PersonNameComponents? = nil) async throws {
    let user = try ensureAnonymousUser()

    // ✅ 新版 API：appleCredential（避免舊的 idToken 小寫簽名 unavailable）
    let cred = OAuthProvider.appleCredential(withIDToken: idToken,
                                             rawNonce: rawNonce,
                                             fullName: fullName)

    let result = try await user.link(with: cred)
    try await writeUserProvider("apple", user: result.user)
  }

  /// 若你已有 Firebase 的 OAuthCredential（外部先組好）
  @available(iOS 13.0, *)
  func upgradeAnonymousWithApple(credential: OAuthCredential) async throws {
    let user = try ensureAnonymousUser()
    let result = try await user.link(with: credential)
    try await writeUserProvider("apple", user: result.user)
  }
}
#endif

// MARK: - Google 登入（無需 import GoogleSignIn）
extension AuthService {

  /// 若你用 Google SDK / 自行 OAuth 拿到 idToken & accessToken，使用此方法
  func upgradeAnonymousWithGoogle(idToken: String, accessToken: String) async throws {
    let user = try ensureAnonymousUser()
    let cred = GoogleAuthProvider.credential(withIDToken: idToken,
                                             accessToken: accessToken)
    let result = try await user.link(with: cred)
    try await writeUserProvider("google", user: result.user)
  }

  /// 若你已持有 Firebase 的 OAuthCredential（外部先組好）
  func upgradeAnonymousWithGoogle(credential: OAuthCredential) async throws {
    let user = try ensureAnonymousUser()
    let result = try await user.link(with: credential)
    try await writeUserProvider("google", user: result.user)
  }
}

