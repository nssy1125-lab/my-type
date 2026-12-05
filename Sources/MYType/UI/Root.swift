import SwiftUI

enum Page: Hashable { case home, history, dictionary }
enum SettingsTab: Hashable { case account, settings, personal, about, help }

struct Root: View {
  @EnvironmentObject var store: Store
  @EnvironmentObject var engine: Engine
  @State private var page = Page.home
  @State private var settings: SettingsTab?

  var body: some View {
    HStack(spacing: 0) {
      Sidebar(page: $page, settings: $settings)
      ZStack(alignment: .top) {
        Color.page
        Dots().mask(LinearGradient(colors: [.black, .black.opacity(0.2)], startPoint: .top, endPoint: .bottom))
        switch page {
        case .home: HomeView(settings: $settings)
        case .history: HistoryView()
        case .dictionary: DictionaryView()
        }
      }
    }
    .overlay { if let tab = settings { SettingsSheet(tab: tab, close: { settings = nil }) } }
    .frame(minWidth: 960, minHeight: 640)
    .ignoresSafeArea()
  }
}

struct Sidebar: View {
  @EnvironmentObject var store: Store
  @EnvironmentObject var engine: Engine
  @Binding var page: Page
  @Binding var settings: SettingsTab?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Image(systemName: "waveform").font(.system(size: 20, weight: .bold))
        Text("MY TYPE").font(.system(size: 24, weight: .heavy))
      }
      .foregroundStyle(Color.ink).padding(.leading, 12).padding(.top, 58).padding(.bottom, 22)
      item(.home, "首页", "house")
      item(.history, "历史记录", "clock")
      item(.dictionary, "词典", "book.closed")
      Spacer()
      status
      Divider().padding(.vertical, 10)
      HStack(spacing: 0) {
        icon("person.crop.circle", .account)
        Spacer()
        icon("gearshape", .settings)
        icon("questionmark.circle", .help).padding(.leading, 14)
      }.padding(.horizontal, 12).padding(.bottom, 18)
    }
    .padding(.horizontal, 16)
    .frame(width: 236)
    .background(Color.side)
  }

  private func item(_ p: Page, _ title: String, _ icon: String) -> some View {
    Button { page = p } label: {
      HStack(spacing: 14) {
        Image(systemName: icon).font(.system(size: 18)).frame(width: 22)
        Text(title).font(.system(size: 18, weight: .medium))
        Spacer()
      }
      .foregroundStyle(Color.ink)
      .padding(.horizontal, 14).frame(height: 48)
      .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(page == p ? Color.pick : .clear))
      .contentShape(Rectangle())
    }.buttonStyle(.plain)
  }

  private func icon(_ name: String, _ tab: SettingsTab) -> some View {
    Button { settings = tab } label: { Image(systemName: name).font(.system(size: 18)).foregroundStyle(Color.dim) }.buttonStyle(.plain)
  }

  /// what still needs doing before it all works
  @ViewBuilder private var status: some View {
    let lines: [(String, SettingsTab?)] = [
      engine.trusted ? nil : ("在「系统设置 › 隐私与安全性 › 辅助功能」打开 MY TYPE", nil),
      engine.loading ? ("听写正在载入…", nil) : nil,
      engine.problem.map { ($0, nil) },
      store.hasKey ? nil : ("还没填 Claude API key，只会贴上听写原文", .account),
    ].compactMap { $0 }
    if !lines.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        ForEach(lines, id: \.0) { l in
          Button { if let t = l.1 { settings = t } else if l.0.contains("辅助功能") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) } } label: {
            HStack(alignment: .top, spacing: 8) {
              Circle().fill(l.0.contains("载入") ? Color.key : Color.orange).frame(width: 7, height: 7).padding(.top, 6)
              Text(l.0).font(.system(size: 13)).foregroundStyle(Color.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
          }.buttonStyle(.plain)
        }
      }
      .padding(16).frame(maxWidth: .infinity, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.card))
    }
  }
}
