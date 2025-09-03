import SwiftUI

struct MainTabsView: View {
    let pinnedAIChatId: String?

    var body: some View {
        TabView {
            // Match
            NavigationStack {
                VStack(spacing: 12) {
                    Text("Match")
                        .font(.title2).bold()
                    if let cid = pinnedAIChatId {
                        Text("Pinned chat: \(cid)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding()
                .navigationTitle("Match")
            }
            .tabItem { Label("Match", systemImage: "heart.fill") }

            // Discover
            NavigationStack {
                VStack(spacing: 12) {
                    Text("Discover").font(.title2).bold()
                    Text("Coming soon").foregroundStyle(.secondary)
                }
                .padding()
                .navigationTitle("Discover")
            }
            .tabItem { Label("Discover", systemImage: "safari") }

            // Chats（暫時用占位，之後再換成 ChatListView）
            NavigationStack {
                VStack(spacing: 12) {
                    Text("Chats").font(.title2).bold()
                    Text("Your conversations will appear here.")
                        .foregroundStyle(.secondary)
                }
                .padding()
                .navigationTitle("Chats")
            }
            .tabItem { Label("Chats", systemImage: "bubble.left.and.bubble.right.fill") }

            // Settings
            NavigationStack {
                VStack(spacing: 12) {
                    Text("Settings").font(.title2).bold()
                    Text("Configure your profile and app.")
                        .foregroundStyle(.secondary)
                }
                .padding()
                .navigationTitle("Settings")
            }
            .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
    }
}

