import Charts
import SwiftUI

struct SettingsSheet: View {
  @State var tab: SettingsTab
  var close: () -> Void

  var body: some View {
    ZStack {
      Color.black.opacity(0.35).onTapGesture(perform: close)
      HStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 6) {
          nav(.account, "账户", "person.crop.circle")
          nav(.settings, "设置", "gearshape")
          nav(.personal, "个性化", "signature")
          nav(.about, "关于", "info.circle")
          nav(.help, "帮助", "questionmark.circle")
          Spacer()
        }
        .padding(22).frame(width: 290).background(Color.side)
        ScrollView {
          Group {
            switch tab {
            case .account: AccountPage()
            case .settings: SettingsPage()
            case .personal: PersonalPage()
            case .about: AboutPage()
            case .help: HelpPage()
            }
          }
          .padding(.horizontal, 48).padding(.vertical, 40).frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(tab)
        .background(Color.page)
      }
      .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
      .overlay(alignment: .topTrailing) {
        Button(action: close) { Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.ink).frame(width: 40, height: 40) }
          .buttonStyle(.plain).keyboardShortcut(.cancelAction).padding(18)
      }
      .shadow(color: .black.opacity(0.25), radius: 30, y: 10)
      .padding(.horizontal, 40).padding(.vertical, 36)
    }
  }

  private func nav(_ t: SettingsTab, _ title: String, _ icon: String) -> some View {
    Button { tab = t } label: {
      HStack(spacing: 14) {
        Image(systemName: icon).font(.system(size: 18)).frame(width: 24)
        Text(title).font(.system(size: 18, weight: .medium))
        Spacer()
      }
      .foregroundStyle(Color.ink).padding(.horizontal, 16).frame(height: 50)
      .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tab == t ? Color.pick : .clear))
      .contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
}

// MARK: - pieces

struct PageTitle: View {
  let text: String
  var body: some View { Text(text).font(.system(size: 38, weight: .heavy)).foregroundStyle(Color.ink).padding(.bottom, 18) }
}

struct Section<C: View>: View {
  let title: String, icon: String
  @ViewBuilder var content: C
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Label(title, systemImage: icon).font(.system(size: 22, weight: .bold)).foregroundStyle(Color.dim).padding(.top, 28).padding(.bottom, 18)
      Divider()
      content
    }
  }
}

struct SettingRow<C: View>: View {
  let title: String, detail: String
  @ViewBuilder var control: C
  var body: some View {
    HStack(alignment: .top, spacing: 24) {
      VStack(alignment: .leading, spacing: 8) {
        Text(title).font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
        Text(detail).font(.system(size: 16)).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 20)
      control
    }.padding(.vertical, 22)
  }
}

// MARK: - 账户

struct AccountPage: View {
  @EnvironmentObject var store: Store
  @State private var key = ""
  @State private var checking = false
  @State private var result: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PageTitle(text: "账户")
      SettingRow(title: "Claude API key", detail: store.hasKey ? "已填好，存在这台 Mac 的钥匙圈里，不会写进任何文件。" : "整理、翻译和提问要用。到 platform.claude.com 自己建一个，贴在这里。") {
        if store.hasKey {
          HStack {
            Button(checking ? "试一下…" : "试一下") { test() }.disabled(checking)
            Button("删掉") { Keychain.set(nil); store.hasKey = false; result = nil }
          }
        } else {
          VStack(alignment: .trailing, spacing: 10) {
            SecureField("sk-ant-…", text: $key).textFieldStyle(.roundedBorder).frame(width: 300)
            HStack {
              Link("去建 key", destination: URL(string: "https://platform.claude.com/settings/keys")!)
              Button("存起来") { Keychain.set(key.trimmingCharacters(in: .whitespacesAndNewlines)); key = ""; store.hasKey = Keychain.get() != nil; test() }.disabled(key.isEmpty)
            }
          }
        }
      }
      if let result { Text(result).font(.system(size: 15)).foregroundStyle(result.hasPrefix("可以") ? Color.mint : Color.orange) }
      Divider()
      SettingRow(title: "准确度", detail: "「最准」用 Claude Sonnet 5.5 整理和翻译，比较慢一点、贵一点。随便问一律用 Sonnet。") {
        Dropdown(options: [(false, "快（Haiku 5.5）"), (true, "最准（Sonnet 5.5）")], value: $store.accurate)
      }
    }
  }

  private func test() {
    checking = true
    Task { @MainActor in
      do {
        let t = try await AI.tidy("嗯那个我明天三点不是四点要开会", AI.Context(app: "备忘录", kind: .notes, tone: Kind.notes.tone, style: "", words: []), accurate: false).text
        result = "可以用。试整理：\(t)"
      } catch { result = error.localizedDescription }
      checking = false
    }
  }
}

// MARK: - 设置

struct SettingsPage: View {
  @EnvironmentObject var store: Store
  @EnvironmentObject var engine: Engine
  @State private var mics: [Devices.Mic] = []
  @State private var choosingTargets = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PageTitle(text: "设置")
      Section(title: "快捷键", icon: "keyboard") {
        SettingRow(title: "语音输入", detail: "按住讲，放开就贴上。快按一下就一直听，再按一下结束。") { Shortcuts(mode: .dictate) }
        SettingRow(title: "翻译", detail: "讲完直接贴上译文。") { Shortcuts(mode: .translate) }
        SettingRow(title: "随便问", detail: "问问题，或先选取文字再讲「改得正式一点」，会直接取代。") { Shortcuts(mode: .ask) }
      }
      Section(title: "语言", icon: "globe") {
        SettingRow(title: "翻译目标", detail: "最多选 3 种。翻成第一种；原话已经是第一种，就翻成第二种。") {
          Button { choosingTargets = true } label: {
            HStack { Text(store.targets.map(Language.named).joined(separator: "，")).lineLimit(1); Spacer(); Image(systemName: "pencil") }
              .font(.system(size: 16)).foregroundStyle(Color.ink).padding(.horizontal, 16).frame(width: 300, height: 48)
              .background(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
          }.buttonStyle(.plain)
        }
        SettingRow(title: "讲的语言", detail: "选你平常讲的，听写最准。") {
          Dropdown(options: [("zh", "中文（可以夹英文）"), ("en", "英文"), ("yue", "粤语"), ("ms", "马来文"), ("auto", "自动判断")], value: $store.language)
        }
      }
      Section(title: "音频", icon: "mic") {
        SettingRow(title: "麦克风", detail: "选择您首选的麦克风。") {
          Dropdown(options: [("", "自动检测（\(Devices.defaultInputName())）")] + mics.map { ($0.uid, $0.name) }, value: $store.microphone)
        }
        SettingRow(title: "交互声音", detail: "开始和结束时发出声音。") { Switch(on: $store.sounds) }
        SettingRow(title: "语音输入时静音", detail: "讲话时先把其他正在播的声音关掉。") { Switch(on: $store.muteWhileTalking) }
        SettingRow(title: "悄悄话模式", detail: "小声讲也听得到，适合在办公室或别人睡觉时用。") { Switch(on: $store.whisperMode) }
      }
      Section(title: "常规", icon: "laptopcomputer") {
        SettingRow(title: "外观", detail: "选择明亮模式或黑暗模式。") {
          Dropdown(options: [("system", "系统"), ("light", "明亮"), ("dark", "黑暗")], value: $store.appearance)
        }
        SettingRow(title: "登录时启动应用", detail: "开机后自动打开 MY TYPE。") {
          Switch(on: Binding(get: { store.atLogin }, set: { store.setLogin($0) }))
        }
        SettingRow(title: "在 Dock 中显示应用", detail: "关掉的话只在选单列显示。") { Switch(on: $store.inDock) }
      }
    }
    .onAppear { mics = Devices.microphones() }
    .sheet(isPresented: $choosingTargets) { TargetsSheet() }
  }
}

/// The keys for one action, with a way to record another.
struct Shortcuts: View {
  @EnvironmentObject var store: Store
  @EnvironmentObject var engine: Engine
  let mode: Mode
  @State private var recording = false
  @State private var live: [Key] = []
  @State private var note: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Array((store.shortcuts[mode] ?? []).enumerated()), id: \.offset) { i, combo in
        HStack(spacing: 8) {
          ForEach(combo, id: \.self) { Chip(text: $0.name) }
          Spacer()
          if (store.shortcuts[mode]?.count ?? 0) > 1 || mode != .dictate {
            Button { store.shortcuts[mode]?.remove(at: i) } label: { Image(systemName: "xmark").foregroundStyle(Color.ink) }.buttonStyle(.plain)
          }
        }
        .padding(6).padding(.trailing, 10).frame(width: 300, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).stroke(Color.line, lineWidth: 1.5))
      }
      if recording {
        HStack(spacing: 8) {
          if live.isEmpty { Text("按下按键…").foregroundStyle(Color.dim).padding(.leading, 8) }
          ForEach(live, id: \.self) { Chip(text: $0.name) }
          Spacer()
          Button("取消") { stop() }.buttonStyle(.plain).foregroundStyle(Color.dim)
        }
        .padding(6).padding(.trailing, 10).frame(width: 300, height: 48, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).stroke(Color.key, lineWidth: 1.5))
      } else {
        Button { startRecording() } label: {
          Text("添加另一个").font(.system(size: 16)).foregroundStyle(Color.ink).padding(.horizontal, 18).frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12).stroke(Color.line, lineWidth: 1.5))
        }.buttonStyle(.plain)
      }
      if let note { Text(note).font(.system(size: 13)).foregroundStyle(Color.orange).frame(width: 300, alignment: .leading) }
    }
  }

  private func startRecording() {
    guard engine.keys.running else { note = "要先在「辅助功能」打开 MY TYPE 才能设快捷键"; return }
    note = nil
    live = []
    recording = true
    engine.keys.capture = { keys, done in
      DispatchQueue.main.async {
        let order: [UInt16] = [59, 62, 58, 61, 55, 54, 56, 60, 63]
        live = keys.sorted { (order.firstIndex(of: $0.code) ?? 99, $0.code) < (order.firstIndex(of: $1.code) ?? 99, $1.code) }
        if done { finish() }
      }
    }
  }

  private func finish() {
    let combo = live
    stop()
    guard !combo.isEmpty else { return }
    if combo.count == 1, !combo[0].isModifier, !(combo[0].code >= 96 && combo[0].code <= 122 && Key(code: combo[0].code).name.hasPrefix("F")) {
      note = "单一个字母或数字键会挡到打字，请配一个 Ctrl、Option 或 Fn。"; return
    }
    for (m, combos) in store.shortcuts where combos.contains(where: { Set($0) == Set(combo) }) {
      note = m == mode ? "已经有这组了。" : "这组已经用在别的功能。"; return
    }
    store.shortcuts[mode, default: []].append(combo)
  }

  private func stop() {
    engine.keys.capture = nil
    recording = false
  }
}

struct TargetsSheet: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("翻译目标").font(.system(size: 22, weight: .bold))
      Text("最多 3 种，照勾选的顺序。").foregroundStyle(Color.dim)
      ScrollView {
        VStack(alignment: .leading, spacing: 4) {
          ForEach(Language.all, id: \.code) { l in
            let i = store.targets.firstIndex(of: l.code)
            Button {
              if let i { if store.targets.count > 1 { store.targets.remove(at: i) } }
              else if store.targets.count < 3 { store.targets.append(l.code) }
            } label: {
              HStack {
                Text(l.name)
                Spacer()
                if let i { Text("\(i + 1)").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 22, height: 22).background(Circle().fill(Color.key)) }
              }
              .font(.system(size: 16)).padding(.horizontal, 12).frame(height: 38).contentShape(Rectangle())
            }.buttonStyle(.plain).opacity(i == nil && store.targets.count >= 3 ? 0.4 : 1)
          }
        }
      }.frame(height: 360)
      HStack { Spacer(); Button("好了") { dismiss() }.keyboardShortcut(.defaultAction) }
    }.padding(26).frame(width: 380)
  }
}

// MARK: - 个性化

struct PersonalPage: View {
  @EnvironmentObject var store: Store

  var body: some View {
    let ok = store.history.filter { $0.status == .ok }
    let byKind = Dictionary(grouping: ok) { store.kind(bundle: $0.bundle) }.mapValues { $0.reduce(0) { $0 + $1.words } }
    let total = max(1, byKind.values.reduce(0, +))
    let apps = Dictionary(grouping: ok.filter { !$0.bundle.isEmpty }) { $0.bundle }.map { ($0.key, $0.value.first?.app ?? $0.key, $0.value.reduce(0) { $0 + $1.words }) }.sorted { $0.2 > $1.2 }

    VStack(alignment: .leading, spacing: 0) {
      PageTitle(text: "个性化")
      Card {
        HStack(alignment: .center, spacing: 30) {
          VStack(alignment: .leading, spacing: 6) {
            Text("用在哪里").font(.system(size: 20)).foregroundStyle(Color.dim)
            if byKind.isEmpty {
              Text("讲几句之后，这里会显示你在哪些 App 用得最多。").foregroundStyle(Color.dim).frame(height: 240)
            } else {
              Chart(Kind.allCases.filter { byKind[$0] != nil }) { k in
                SectorMark(angle: .value("字数", byKind[k] ?? 0), innerRadius: .ratio(0.55), angularInset: 2).foregroundStyle(by: .value("类别", k.name)).cornerRadius(4)
              }
              .chartForegroundStyleScale(range: [Color.key, Color.key.opacity(0.7), Color.key.opacity(0.5), Color.key.opacity(0.32), Color.key.opacity(0.18)])
              .chartLegend(.hidden).frame(width: 260, height: 260)
            }
          }
          VStack(alignment: .leading, spacing: 0) {
            HStack { Text("类别"); Spacer(); Text("占比") }.font(.system(size: 15)).foregroundStyle(Color.dim).padding(.bottom, 10)
            Divider()
            ForEach(Kind.allCases.filter { byKind[$0] != nil }.sorted { byKind[$0]! > byKind[$1]! }) { k in
              HStack { Label(k.name, systemImage: k.icon); Spacer(); Text(String(format: "%.1f%%", Double(byKind[k]!) * 100 / Double(total))) }
                .font(.system(size: 17)).foregroundStyle(Color.ink).padding(.vertical, 12)
              Divider()
            }
          }.frame(maxWidth: 300)
        }
      }

      Section(title: "每种 App 的语气", icon: "text.bubble") {
        Text("整理时照你贴到的 App 换语气。可以直接改这些字。").font(.system(size: 15)).foregroundStyle(Color.dim).padding(.top, 16)
        ForEach(Kind.allCases) { k in
          HStack(alignment: .top, spacing: 16) {
            Label(k.name, systemImage: k.icon).font(.system(size: 16, weight: .semibold)).frame(width: 130, alignment: .leading).padding(.top, 6)
            TextField(k.tone, text: Binding(get: { store.tone(k) }, set: { store.tones[k.rawValue] = $0 }), axis: .vertical)
              .textFieldStyle(.roundedBorder).font(.system(size: 15))
            Button { store.tones[k.rawValue] = nil } label: { Image(systemName: "arrow.uturn.backward") }.buttonStyle(.plain).foregroundStyle(Color.dim).help("改回原本的").padding(.top, 6)
          }.padding(.vertical, 10)
        }
      }

      Section(title: "我的写作习惯", icon: "signature") {
        Text("例如：英文品牌名照原样、数字用阿拉伯数字、不用感叹号。").font(.system(size: 15)).foregroundStyle(Color.dim).padding(.top, 16)
        TextEditor(text: $store.style).font(.system(size: 15)).frame(height: 110).padding(8)
          .background(RoundedRectangle(cornerRadius: 10).stroke(Color.line)).padding(.vertical, 12)
      }

      if !apps.isEmpty {
        Section(title: "App 归在哪一类", icon: "square.grid.2x2") {
          ForEach(apps.prefix(20), id: \.0) { bundle, name, _ in
            HStack {
              Text(name).font(.system(size: 16))
              Spacer()
              Dropdown(options: Kind.allCases.map { ($0, $0.name) }, value: Binding(get: { store.kind(bundle: bundle) }, set: { store.appKinds[bundle] = $0.rawValue }), width: 200)
            }.padding(.vertical, 8)
          }
        }
      }
    }
  }
}

// MARK: - 关于 / 帮助

struct AboutPage: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      PageTitle(text: "关于")
      Text("MY TYPE 0.2").font(.system(size: 18, weight: .bold))
      Text("免费、开源的听写 App，用起来像 Typeless。听写用 Whisper large-v3-turbo，在这台 Mac 上跑；整理、翻译和提问用 Claude。").foregroundStyle(Color.dim)
      Button("打开资料夹（历史记录、词典）") { NSWorkspace.shared.open(Store.folder) }
    }.font(.system(size: 16))
  }
}

struct HelpPage: View {
  @EnvironmentObject var store: Store
  var body: some View {
    let k = { (m: Mode) in store.shortcuts[m]?.first?.map(\.name).joined(separator: " + ") ?? "未设定" }
    VStack(alignment: .leading, spacing: 18) {
      PageTitle(text: "帮助")
      tip("讲话", "按住 \(k(.dictate)) 讲，放开就贴到光标的位置。快按一下就一直听，再按一下结束，按 Esc 取消。")
      tip("翻译", "按住 \(k(.translate)) 讲，贴上的是译文。")
      tip("随便问", "按住 \(k(.ask)) 问问题，答案会在右上角出现。先选取一段文字再讲「改正式一点」「翻成英文」，会直接改掉选取的文字。")
      tip("贴不进去", "光标不在打字的地方时，到「历史记录」把那一条复制出来。")
      tip("讲错的词", "到「词典」加进去，下次就写对。")
      tip("跟 Typeless 一起开", "两个都用 Left Ctrl 会一起动。要比较的话，在设置里把其中一个换成别的键。")
    }
  }
  private func tip(_ t: String, _ d: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(t).font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
      Text(d).font(.system(size: 16)).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
    }
  }
}
