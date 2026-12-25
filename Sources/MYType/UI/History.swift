import SwiftUI

struct HistoryView: View {
  @EnvironmentObject var store: Store
  @EnvironmentObject var engine: Engine
  @State private var filter = 0
  @State private var clearing = false
  @State private var limit = 60
  @State private var query = ""

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 26) {
        HStack {
          BigTitle(text: "历史记录")
          Spacer()
          Menu {
            Button("清空历史记录", role: .destructive) { clearing = true }
          } label: { Image(systemName: "ellipsis").font(.system(size: 20, weight: .bold)).foregroundStyle(Color.ink) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }.padding(.top, 48)

        VStack(alignment: .leading, spacing: 0) {
          HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
              Label("保存历史", systemImage: "internaldrive").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
              Text("选择在此设备上保留历史记录的时间。").font(.system(size: 16)).foregroundStyle(Color.dim)
            }
            Spacer()
            Dropdown(options: [(-1, "永远"), (30, "30 天"), (7, "7 天"), (1, "24 小时"), (0, "不保存")], value: $store.keep, width: 280)
          }.padding(22)
          Divider().padding(.horizontal, 22)
          VStack(alignment: .leading, spacing: 8) {
            Label("您的数据保持私密", systemImage: "lock").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
            Text("声音只在这台 Mac 上转成文字，录音不会上传。整理、翻译和提问时，文字会送去 Claude。历史记录只存在这台 Mac。").font(.system(size: 16)).foregroundStyle(Color.dim)
          }.padding(22)
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.well))

        HStack(spacing: 16) {
          Tabs(items: [(0, "全部", nil), (1, "听写", nil), (2, "问任何问题", nil)], pick: $filter)
          Spacer()
          HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.dim)
            TextField("搜索历史", text: $query).textFieldStyle(.plain).font(.system(size: 16))
            if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.dim) }.buttonStyle(.plain) }
          }
          .padding(.horizontal, 14).frame(width: 300, height: 42)
          .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.well))
        }

        let q = query.trimmingCharacters(in: .whitespaces)
        let all = store.history.filter { e in
          (filter == 0 || (filter == 1 ? e.mode != .ask : e.mode == .ask)) &&
          (q.isEmpty || e.text.localizedCaseInsensitiveContains(q) || e.raw.localizedCaseInsensitiveContains(q) || (e.question ?? "").localizedCaseInsensitiveContains(q))
        }.sorted { $0.date > $1.date }
        let shown = Array(all.prefix(limit))
        if shown.isEmpty && !q.isEmpty {
          Text("找不到「\(q)」。").font(.system(size: 16)).foregroundStyle(Color.dim).padding(.top, 30).frame(maxWidth: .infinity)
        } else if shown.isEmpty {
          Text(store.keep == 0 ? "现在设成不保存历史。" : "还没有记录。按住 \(store.shortcuts[.dictate]?.first?.map(\.name).joined(separator: " + ") ?? "快捷键") 讲话试试。")
            .font(.system(size: 16)).foregroundStyle(Color.dim).padding(.top, 30).frame(maxWidth: .infinity)
        }
        ForEach(days(shown), id: \.0) { day, items in
          VStack(alignment: .leading, spacing: 12) {
            Text(day).font(.system(size: 16)).foregroundStyle(Color.dim)
            VStack(spacing: 0) {
              ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                if i > 0 { Divider().padding(.horizontal, 22) }
                Row(entry: e)
              }
            }
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.line))
          }
        }
        if all.count > limit {
          // more rows are drawn only when the list is scrolled this far
          ProgressView().controlSize(.small).frame(maxWidth: .infinity).onAppear { limit += 200 }
        }
      }
      .padding(.horizontal, 44).padding(.bottom, 40).frame(maxWidth: 1100)
    }
    .onChange(of: filter) { limit = 60 }
    .onChange(of: query) { limit = 60 }
    .alert("清空全部历史记录？", isPresented: $clearing) {
      Button("清空", role: .destructive) { store.history = []; store.prune() }
      Button("取消", role: .cancel) {}
    } message: { Text("会删掉这台 Mac 上全部的听写记录，不能复原。统计数字也会归零。") }
  }

  private func days(_ list: [Entry]) -> [(String, [Entry])] {
    let cal = Calendar.current
    var out: [(String, [Entry])] = []
    for e in list {
      let label = cal.isDateInToday(e.date) ? "今天" : cal.isDateInYesterday(e.date) ? "昨天" : e.date.formatted(.dateTime.month().day().weekday())
      if out.last?.0 == label { out[out.count - 1].1.append(e) } else { out.append((label, [e])) }
    }
    return out
  }
}

struct Row: View {
  @EnvironmentObject var store: Store
  @EnvironmentObject var engine: Engine
  let entry: Entry
  @State private var hover = false
  @State private var copied = false

  var body: some View {
    HStack(alignment: .top, spacing: 22) {
      Text(entry.date.formatted(.dateTime.hour().minute())).font(.system(size: 16)).foregroundStyle(Color.dim).frame(width: 82, alignment: .leading)
      VStack(alignment: .leading, spacing: 6) {
        if entry.mode != .dictate {
          Text(entry.mode == .translate ? "翻译" : "问：\(entry.question ?? "")").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.dim).lineLimit(2)
        }
        switch entry.status {
        case .ok: Text(entry.text).font(.system(size: 17)).foregroundStyle(Color.ink).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        case .silent: Label("音频无声。", systemImage: "info.circle").labelStyle(.titleAndIcon).font(.system(size: 17)).foregroundStyle(Color.dim)
        case .failed: Text("没完成：\(entry.error ?? "")").font(.system(size: 17)).foregroundStyle(Color.dim)
        }
      }
      Spacer(minLength: 0)
      HStack(spacing: 6) {
        if entry.status != .ok, FileManager.default.fileExists(atPath: Store.audio(entry.id).path) {
          Button { engine.retry(entry) } label: { Label("重试", systemImage: "arrow.clockwise").font(.system(size: 15, weight: .medium)).padding(.horizontal, 14).frame(height: 36).background(RoundedRectangle(cornerRadius: 10).fill(Color.well)) }.buttonStyle(.plain)
        }
        if hover, let ms = entry.ms {
          Text(took(ms)).font(.system(size: 13)).foregroundStyle(Color.dim).help("听写 + 整理所花的时间")
        }
        if entry.status == .ok && hover {
          Button { copy(entry.text); copied = true } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 32, height: 32) }.buttonStyle(.plain).help("复制")
        }
        Menu {
          if entry.status == .ok { Button("复制") { copy(entry.text) } }
          if !entry.raw.isEmpty { Button("复制听写原文") { copy(entry.raw) } }
          if entry.mode == .dictate && !entry.raw.isEmpty && store.hasKey { Button("重新整理") { engine.retidy(entry) } }
          Divider()
          Button("删除", role: .destructive) { store.remove(entry) }
        } label: { Image(systemName: "ellipsis").foregroundStyle(Color.dim).frame(width: 32, height: 32) }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().opacity(hover || entry.status != .ok ? 1 : 0)
      }.foregroundStyle(Color.dim)
    }
    .padding(.horizontal, 22).padding(.vertical, 20)
    .contentShape(Rectangle())
    .onHover { hover = $0; if !$0 { copied = false } }
  }

  private func took(_ ms: [String: Int]) -> String {
    let total = Double((ms["hear"] ?? 0) + (ms["ai"] ?? 0)) / 1000
    return String(format: "%.1f 秒", total)
  }

  private func copy(_ s: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
  }
}
