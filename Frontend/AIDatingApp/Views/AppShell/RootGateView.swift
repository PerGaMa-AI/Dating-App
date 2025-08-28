//
//  RootGateView.swift
//  AIDatingApp
//

import SwiftUI
import FirebaseAuth
import FirebaseFirestore

final class AppGateVM: ObservableObject {
    @Published var isLoading = true
    @Published var shouldShowOnboarding = true
    @Published var pinnedAIChatId: String?

    private let formId = "onboarding_v1"
    private var obListener: ListenerRegistration?
    private var userListener: ListenerRegistration?

    deinit { obListener?.remove(); userListener?.remove() }

    /// 啟動 gate：確保登入、掛監聽 Onboarding 與使用者資料
    func boot() async {
        // 1) 確保有身份（匿名即可）
        if Auth.auth().currentUser == nil {
            _ = try? await Auth.auth().signInAnonymously()
        }
        guard let uid = Auth.auth().currentUser?.uid else {
            await MainActor.run { self.isLoading = false }
            return
        }
        let db = Firestore.firestore()

        await MainActor.run { self.isLoading = true }

        // 2) 清舊監聽
        obListener?.remove()
        userListener?.remove()

        // 3) 監聽 Onboarding 狀態（完成就切頁）
        obListener = db.collection("users").document(uid)
            .collection("onboarding").document(formId)
            .addSnapshotListener { [weak self] snap, err in
                Task { @MainActor in
                    guard let self else { return }
                    // 若取不到資料也先顯示 Onboarding（status 為 nil 視為未完成）
                    let status = snap?.data()?["status"] as? String
                    self.shouldShowOnboarding = (status != "completed")
                    self.isLoading = false
                    #if DEBUG
                    print("🧭 OB status:", status ?? "(nil)", " err:", err?.localizedDescription ?? "nil")
                    #endif
                }
            }

        // 4) 監聽 pinnedAIChatId
        userListener = db.collection("users").document(uid)
            .addSnapshotListener { [weak self] snap, _ in
                Task { @MainActor in
                    guard let self else { return }
                    let pinned = (snap?.data()?["system"] as? [String: Any])?["pinnedAIChatId"] as? String
                    self.pinnedAIChatId = pinned
                }
            }
    }
}

struct RootGateView: View {
    @StateObject private var gate = AppGateVM()

    // ⬇️ 偵錯：一鍵強制顯示 Onboarding 以確認畫面能否出來
    #if DEBUG
    @State private var forceShowOnboarding = false
    #endif

    var body: some View {
        ZStack {
            Group {
                if gate.isLoading {
                    ProgressView("Booting…")
                } else if shouldShowOnboarding {
                    OnboardingFlowView()                  // ← 確保此檔案 Target Membership 有勾 App
                        .environmentObject(gate)
                } else {
                    MainTabsView(pinnedAIChatId: gate.pinnedAIChatId)
                }
            }

            // 🧩 Debug HUD：顯示 gate 狀態，方便判斷為什麼是空白
            VStack {
                Spacer()
                #if DEBUG
                HStack {
                    Text("isLoading: \(gate.isLoading ? "true" : "false")  ·  shouldShowOnboarding: \(shouldShowOnboarding ? "true" : "false")")
                        .font(.caption).padding(8)
                        .background(.ultraThinMaterial).cornerRadius(8)
                    Spacer()
                    Toggle("Force Onboarding", isOn: $forceShowOnboarding)
                        .labelsHidden()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                #endif
            }
        }
        .onAppear {
            Task { await gate.boot() }
        }
    }

    private var shouldShowOnboarding: Bool {
        #if DEBUG
        return forceShowOnboarding || gate.shouldShowOnboarding
        #else
        return gate.shouldShowOnboarding
        #endif
    }
}

