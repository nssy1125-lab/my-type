import SwiftUI

struct HomeView: View {
  @EnvironmentObject var store: Store
  @Binding var settings: SettingsTab?

  var body: some View {
    let s = store.insights
    ScrollView {
      HStack(alignment: .top, spacing: 28) {
        VStack(alignment: .leading, spacing: 22) {
          Text("说话，不要打字").font(.system(size: 58, weight: .heavy)).foregroundStyle(Color.ink).padding(.top, 44)
          Text("洞察").font(.system(size: 34, weight: .heavy)).foregroundStyle(Color.dim).padding(.top, 18)
          Grid(horizontalSpacing: 22, verticalSpacing: 22) {
            GridRow {
              stat(big(s.words), "字", "口述字数")
              stat(String(format: s.savedHours < 10 ? "%.1f" : "%.0f", s.savedHours), "小时", "节省时间")
            }
            GridRow {
              stat("\(s.perMinute)", "每分钟字数", "平均口述速度")
              Card { duration(s.seconds) }
            }
          }
          Card {
            VStack(alignment: .leading, spacing: 28) {
              HStack {
                streak(s.activeDays, "活跃天数"); Spacer()
                streak(s.streak, "当前连续天数"); Spacer()
                streak(s.longest, "最长连续天数"); Spacer()
              }
              Heatmap(perDay: s.perDay)
            }
          }
          Button { settings = .personal } label: { personal }.buttonStyle(.plain)
        }
        .frame(maxWidth: 760)
        VStack(spacing: 22) { ShortcutsCard().padding(.top, 196) }.frame(width: 260)
      }
      .padding(.horizontal, 44).padding(.bottom, 40)
    }
  }

  private func big(_ n: Int) -> String { n >= 10000 ? String(format: "%.1fK", Double(n) / 1000) : "\(n)" }

  private func stat(_ v: String, _ unit: String, _ label: String) -> some View {
    Card {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
          Text(v).font(.system(size: 40, weight: .bold))
          Text(unit).font(.system(size: 18, weight: .bold))
        }.foregroundStyle(Color.ink)
        Text(label).font(.system(size: 20)).foregroundStyle(Color.dim)
      }
    }
  }

  private func duration(_ secs: Double) -> some View {
    let m = Int(secs / 60)
    return VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        if m >= 60 { Text("\(m / 60)").font(.system(size: 40, weight: .bold)); Text("小时").font(.system(size: 18, weight: .bold)) }
        Text("\(m % 60)").font(.system(size: 40, weight: .bold)); Text("分钟").font(.system(size: 18, weight: .bold))
      }.foregroundStyle(Color.ink)
      Text("总口述时间").font(.system(size: 20)).foregroundStyle(Color.dim)
    }
  }

  private func streak(_ n: Int, _ label: String) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text("\(n)").font(.system(size: 40, weight: .bold))
        Text("天").font(.system(size: 18, weight: .bold))
      }.foregroundStyle(Color.ink)
      Text(label).font(.system(size: 20)).foregroundStyle(Color.dim)
    }
  }

  private var personal: some View {
    let kinds = Dictionary(grouping: store.history.filter { $0.status == .ok }) { store.kind(bundle: $0.bundle) }.mapValues { $0.reduce(0) { $0 + $1.words } }
    let total = max(1, kinds.values.reduce(0, +))
    let top = kinds.max { $0.value < $1.value }
    return Card {
      HStack(spacing: 18) {
        Image(systemName: "signature").font(.system(size: 22)).foregroundStyle(Color.dim)
          .frame(width: 44, height: 44).background(RoundedRectangle(cornerRadius: 12).fill(Color.well))
        VStack(alignment: .leading, spacing: 4) {
          Text("个性化").font(.system(size: 22, weight: .bold)).foregroundStyle(Color.ink)
          Text("词典 \(store.words.count) 个词，每种 App 有自己的语气" + (top.map { "。最常用在\($0.key.name)（\(Int(Double($0.value) * 100 / Double(total)))%）" } ?? ""))
            .font(.system(size: 15)).foregroundStyle(Color.dim)
        }
        Spacer()
        Image(systemName: "chevron.right").foregroundStyle(Color.dim)
      }
    }
  }
}

struct ShortcutsCard: View {
  @EnvironmentObject var store: Store
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      row("口述", .dictate)
      row("翻译", .translate)
      row("问任何问题", .ask)
    }
    .padding(26).frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.well))
  }
  private func row(_ title: String, _ m: Mode) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(title).font(.system(size: 16)).foregroundStyle(Color.dim)
      ForEach(Array((store.shortcuts[m] ?? []).enumerated()), id: \.offset) { _, combo in
        HStack(spacing: 8) { ForEach(combo, id: \.self) { Chip(text: $0.name) } }
      }
    }.padding(.bottom, 6)
  }
}

/// A square per day for the last half year, darker for more words.
struct Heatmap: View {
  let perDay: [Date: Int]
  private let weeks = 26
  var body: some View {
    let cal = Calendar.current
    let today = cal.startOfDay(for: Date())
    let weekday = cal.component(.weekday, from: today) - 1
    let start = cal.date(byAdding: .day, value: -(weeks - 1) * 7 - weekday, to: today)!
    let most = Double(max(1, perDay.values.max() ?? 1))
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 10) {
        VStack(spacing: 6) { ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { Text($0.element).font(.system(size: 12)).foregroundStyle(Color.dim).frame(height: 22) } }
        GeometryReader { g in
          let size = min(26, (g.size.width - CGFloat(weeks - 1) * 5) / CGFloat(weeks))
          HStack(spacing: 5) {
            ForEach(0..<weeks, id: \.self) { w in
              VStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { d in
                  let day = cal.date(byAdding: .day, value: w * 7 + d, to: start)!
                  RoundedRectangle(cornerRadius: 6, style: .continuous).fill(shade(day > today ? nil : Double(perDay[day] ?? 0) / most)).frame(width: size, height: 22)
                }
              }
            }
          }
        }.frame(height: 7 * 22 + 6 * 6)
      }
      HStack(spacing: 0) {
        ForEach(0..<weeks, id: \.self) { w in
          let day = cal.date(byAdding: .day, value: w * 7, to: start)!
          let first = cal.component(.day, from: day) <= 7
          Text(first ? "\(cal.component(.month, from: day))月" : "").font(.system(size: 12)).foregroundStyle(Color.dim).fixedSize().frame(maxWidth: .infinity, alignment: .leading)
        }
      }.padding(.leading, 22)
      HStack(spacing: 6) {
        Text("更少").font(.system(size: 14)).foregroundStyle(Color.dim)
        ForEach([0.1, 0.35, 0.65, 1.0], id: \.self) { RoundedRectangle(cornerRadius: 4).fill(shade($0)).frame(width: 18, height: 18) }
        Text("更多").font(.system(size: 14)).foregroundStyle(Color.dim)
      }
    }
  }
  private func shade(_ v: Double?) -> Color {
    guard let v else { return .clear }
    if v <= 0 { return Color.well }
    return Color.key.opacity(v < 0.2 ? 0.16 : v < 0.45 ? 0.32 : v < 0.75 ? 0.55 : 0.95)
  }
}
