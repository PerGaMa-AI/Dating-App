//
//  RootGateView.swift
//  AIDatingApp
//

import SwiftUI

struct RootGateView: View {
  // ✅ 使用 App 注入的全域 gate，不要自己 new
  @EnvironmentObject var gate: AppGateVM

  // 🔧 Debug：手動強制顯示 Onboarding
  #if DEBUG
  @State private var forceShowOnboarding = false
  #endif

  var body: some View {
    ZStack {
      Group {
        if effectiveShouldShowOnboarding {
          OnboardingFlowView() // 內部 Finish 會先翻 gate.shouldShowOnboarding，再背景 finalize
        } else {
          // 如果你的 MainTabsView 有接 pinnedAIChatId，保留參數；沒有就改成 MainTabsView()
          MainTabsView(pinnedAIChatId: gate.pinnedAIChatId)
        }
      }

      // 🧰 Debug HUD：看目前 gating 狀態
      #if DEBUG
      VStack {
        Spacer()
        HStack {
          Text("shouldShowOnboarding: \(gate.shouldShowOnboarding ? "true" : "false")")
            .font(.caption)
            .padding(8)
            .background(.ultraThinMaterial)
            .cornerRadius(8)
          Spacer()
          Toggle("Force Onboarding", isOn: $forceShowOnboarding)
            .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
      }
      #endif
    }
    // 啟動時同步一次雲端旗標（若 files/forms 有設旗標就會生效）
    .task { await gate.refresh() }
  }

  private var effectiveShouldShowOnboarding: Bool {
    #if DEBUG
    return forceShowOnboarding || gate.shouldShowOnboarding
    #else
    return gate.shouldShowOnboarding
    #endif
  }
}

