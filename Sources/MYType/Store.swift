import AppKit
import Foundation
import ServiceManagement

enum Mode: String, Codable { case dictate, translate, ask }
enum Status: String, Codable { case ok, silent, failed }

/// One time the key was held.
struct Entry: Codable, Identifiable, Equatable {
  var id = UUID()
  var date = Date()
  var mode: Mode
  var status: Status
  var text: String        // what was typed, or the answer
  var raw: String = ""    // what Whisper heard
  var question: String?   // ask: what was asked
  var seconds: Double
  var app: String = ""
  var bundle: String = ""
  var error: String?
  var ms: [String: Int]?  // how long each step took: hear (Whisper), ai (Claude)
  var words: Int { status == .ok ? Count.words(mode == .ask ? (question ?? raw) : text) : 0 }
}

enum Count {
  /// Chinese counts by character, other languages by word.
  static func words(_ s: String) -> Int {
    var n = 0, inWord = false
    for c in s.unicodeScalars {
      let v = c.value
      if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) || (0x3040...0x30FF).contains(v) || (0xAC00...0xD7AF).contains(v) { n += 1; inWord = false }
      else if CharacterSet.alphanumerics.contains(c) { if !inWord { n += 1; inWord = true } }
      else { inWord = false }
    }
    return n
  }
}

struct Word: Codable, Identifiable, Hashable {
  var id = UUID()
  var text: String
  var auto: Bool
  var added = Date()
  /// how Whisper has misheard it (e.g. "HicksView" for Higgsfield); always changed to `text`
  var heard: [String]? = nil

  /// for Claude: the word, and how it has been misheard before
  var prompt: String { (heard ?? []).isEmpty ? text : "\(text)（常被听成：\(heard!.joined(separator: "、"))）" }
}

/// A key on the keyboard, by its key code. Modifiers count left and right apart.
struct Key: Codable, Hashable {
  let code: UInt16
  static let leftCtrl = Key(code: 59), rightCtrl = Key(code: 62), leftShift = Key(code: 56), rightShift = Key(code: 60)
  static let leftOption = Key(code: 58), rightOption = Key(code: 61), leftCmd = Key(code: 55), rightCmd = Key(code: 54), fn = Key(code: 63)
  static let space = Key(code: 49), escape = Key(code: 53)
  /// the bit for each modifier key in a CGEvent's flags
  static let bits: [UInt16: UInt64] = [59: 0x1, 62: 0x2000, 56: 0x2, 60: 0x4, 55: 0x8, 54: 0x10, 58: 0x20, 61: 0x40, 63: 0x800000]
  var isModifier: Bool { Key.bits[code] != nil }

  var name: String {
    let named: [UInt16: String] = [59: "Left Ctrl", 62: "Right Ctrl", 56: "Left Shift", 60: "Right Shift", 58: "Left Option", 61: "Right Option", 55: "Left Cmd", 54: "Right Cmd", 63: "Fn", 49: "Space", 53: "Esc", 36: "Return", 48: "Tab", 51: "Delete", 50: "`",
      122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15"]
    if let n = named[code] { return n }
    let letters: [UInt16: String] = [0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H", 34: "I", 38: "J", 40: "K", 37: "L", 46: "M", 45: "N", 31: "O", 35: "P", 12: "Q", 15: "R", 1: "S", 17: "T", 32: "U", 9: "V", 13: "W", 7: "X", 16: "Y", 6: "Z",
      29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9"]
    return letters[code] ?? "Key \(code)"
  }
}

typealias Combo = [Key]

/// The kinds of app, each written to in its own tone.
enum Kind: String, Codable, CaseIterable, Identifiable {
  case chat, mail, ai, notes, other
  var id: String { rawValue }
  var name: String { ["chat": "聊天", "mail": "邮件", "ai": "AI 助手", "notes": "笔记和文件", "other": "其他"][rawValue]! }
  var icon: String { ["chat": "bubble.left.and.bubble.right", "mail": "envelope", "ai": "sparkles", "notes": "doc.text", "other": "ellipsis"][rawValue]! }
  var tone: String {
    switch self {
    case .chat: return "像传讯息一样口语、简短，不要变正式；句尾不用句号。讲了几件事还是分行列出。"
    case .mail: return "完整通顺的句子，礼貌但不客套，太长就分段。"
    case .ai: return "写成清楚的指令或问题，技术词和英文原样保留；有几件事就列点，让 AI 好读。"
    case .notes: return "整理成清楚的重点，适合的地方用清单。"
    case .other: return "自然通顺，照原本的语气。"
    }
  }
  static func of(bundle: String, overrides: [String: Kind]) -> Kind {
    if let k = overrides[bundle] { return k }
    let b = bundle.lowercased()
    let table: [(Kind, [String])] = [
      (.ai, ["com.anthropic", "com.openai", "com.todesktop.230313mzl4w4u92", "com.microsoft.vscode", "com.apple.terminal", "com.googlecode.iterm2", "dev.warp", "com.exafunction.windsurf", "dev.zed", "com.mitchellh.ghostty", "com.google.antigravity"]),
      (.chat, ["whatsapp", "com.apple.mobilesms", "telegram", "slack", "xinwechat", "discord", "line", "com.facebook.archon", "messenger", "signal"]),
      (.mail, ["com.apple.mail", "outlook", "smartemail", "superhuman", "spark", "airmail", "mimestream"]),
      (.notes, ["com.apple.notes", "notion", "obsidian", "com.microsoft.word", "pages", "bear", "craft", "evernote", "lark", "feishu"]),
    ]
    for (k, keys) in table where keys.contains(where: { b.contains($0) }) { return k }
    return .other
  }
}

struct Language: Hashable {
  let code: String, name: String
  static let all = [Language(code: "en-US", name: "英语（美国）"), Language(code: "zh-CN", name: "简体中文"), Language(code: "zh-TW", name: "繁體中文"), Language(code: "ms", name: "马来语"),
    Language(code: "ja", name: "日语"), Language(code: "ko", name: "韩语"), Language(code: "es", name: "西班牙语"), Language(code: "fr", name: "法语"), Language(code: "de", name: "德语"),
    Language(code: "th", name: "泰语"), Language(code: "vi", name: "越南语"), Language(code: "id", name: "印尼语"), Language(code: "ta", name: "泰米尔语"), Language(code: "hi", name: "印地语"),
    Language(code: "pt", name: "葡萄牙语"), Language(code: "it", name: "意大利语"), Language(code: "ru", name: "俄语"), Language(code: "ar", name: "阿拉伯语")]
  static func named(_ c: String) -> String { all.first { $0.code == c }?.name ?? c }
}

/// Everything the app keeps, in ~/Library/Application Support/MY TYPE.
final class Store: ObservableObject {
  static let folder: URL = {
    // MYTYPE_HOME: somewhere else, for trying things without touching the real history
    let u = ProcessInfo.processInfo.environment["MYTYPE_HOME"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MY TYPE")
    try? FileManager.default.createDirectory(at: u.appendingPathComponent("audio"), withIntermediateDirectories: true)
    return u
  }()
  static func audio(_ id: UUID) -> URL { folder.appendingPathComponent("audio/\(id.uuidString).wav") }

  @Published var history: [Entry] = [] { didSet { save(history, "history.json"); insights = Insights(history) } }
  /// worked out once per change, not on every redraw of the first page
  @Published private(set) var insights = Insights([])
  @Published var words: [Word] = [] { didSet { save(words, "dictionary.json") } }
  @Published var shortcuts: [Mode: [Combo]] { didSet { save(shortcuts.map { [$0.key.rawValue: $0.value.map { $0.map(\.code) }] }, "shortcuts.json") } }

  // settings
  @Published var keep: Int { didSet { put(keep, "keep"); prune() } }              // days; 0 = never keep, -1 = forever
  @Published var language: String { didSet { put(language, "language") } }        // zh, en, yue, auto
  @Published var targets: [String] { didSet { put(targets, "targets") } }
  @Published var microphone: String { didSet { put(microphone, "microphone") } }  // device UID, "" = automatic
  @Published var sounds: Bool { didSet { put(sounds, "sounds") } }
  @Published var muteWhileTalking: Bool { didSet { put(muteWhileTalking, "mute") } }
  @Published var whisperMode: Bool { didSet { put(whisperMode, "whisperMode") } }
  @Published var appearance: String { didSet { put(appearance, "appearance"); applyLook() } } // system, light, dark
  @Published var inDock: Bool { didSet { put(inDock, "dock"); applyLook() } }
  @Published var accurate: Bool { didSet { put(accurate, "accurate") } }            // Sonnet instead of Haiku
  @Published var style: String { didSet { put(style, "style") } }
  @Published var tones: [String: String] { didSet { put(tones, "tones") } }         // Kind -> tone
  @Published var appKinds: [String: String] { didSet { put(appKinds, "appKinds") } } // bundle -> Kind
  @Published var hasKey = Keychain.get() != nil
  @Published var atLogin = SMAppService.mainApp.status == .enabled

  private let d = UserDefaults.standard
  private func put(_ v: Any, _ k: String) { d.set(v, forKey: k) }

  init() {
    keep = d.object(forKey: "keep") as? Int ?? -1
    language = d.string(forKey: "language") ?? "zh"
    targets = d.stringArray(forKey: "targets") ?? ["en-US", "zh-CN"]
    microphone = d.string(forKey: "microphone") ?? ""
    sounds = d.object(forKey: "sounds") as? Bool ?? true
    muteWhileTalking = d.object(forKey: "mute") as? Bool ?? true
    whisperMode = d.object(forKey: "whisperMode") as? Bool ?? false
    appearance = d.string(forKey: "appearance") ?? "system"
    inDock = d.object(forKey: "dock") as? Bool ?? true
    accurate = d.object(forKey: "accurate") as? Bool ?? false
    style = d.string(forKey: "style") ?? ""
    tones = d.dictionary(forKey: "tones") as? [String: String] ?? [:]
    appKinds = d.dictionary(forKey: "appKinds") as? [String: String] ?? [:]
    shortcuts = [.dictate: [[.leftCtrl]], .translate: [[.leftCtrl, .leftShift]], .ask: [[.leftCtrl, .space]]]
    if let raw: [[String: [[UInt16]]]] = load("shortcuts.json") {
      var s: [Mode: [Combo]] = [:]
      for item in raw { for (k, v) in item { if let m = Mode(rawValue: k) { s[m] = v.map { $0.map(Key.init) } } } }
      if !s.isEmpty { shortcuts = s }
    }
    history = load("history.json") ?? []
    insights = Insights(history)
    words = load("dictionary.json") ?? Store.starterWords
    prune()
  }

  /// What a new dictionary starts with; Whisper often mishears these.
  static let starterWords: [Word] = ["Claude", "Claude Code", "ChatGPT", "Codex", "Whisper", "GitHub", "Instagram", "YouTube"].map { Word(text: $0, auto: false) }

  func tone(_ k: Kind) -> String { tones[k.rawValue] ?? k.tone }
  func kind(bundle: String) -> Kind { Kind.of(bundle: bundle, overrides: appKinds.compactMapValues(Kind.init(rawValue:))) }

  /// Whisper spells better when shown the words first; its prompt only holds so much.
  var whisperPrompt: String {
    var out: [String] = [], len = 0
    for w in words.sorted(by: { !$0.auto && $1.auto }) where len + w.text.count < 180 { out.append(w.text); len += w.text.count + 1 }
    return language == "en" ? "Words: \(out.joined(separator: ", "))." : "以下是简体中文，可能夹杂英文：\(out.joined(separator: "、"))。"
  }

  func add(_ e: Entry) {
    guard keep != 0 else { return }
    history.insert(e, at: 0)
  }

  func replace(_ e: Entry) {
    if let i = history.firstIndex(where: { $0.id == e.id }) { history[i] = e }
  }

  func remove(_ e: Entry) {
    history.removeAll { $0.id == e.id }
    try? FileManager.default.removeItem(at: Store.audio(e.id))
  }

  /// Every misheard form in the dictionary changed to the word itself. Latin forms
  /// match whole words, any case, with or without the spaces between their parts.
  func fixHeard(_ s: String) -> String {
    var out = s
    for w in words {
      for h in w.heard ?? [] where Store.canMishear(h, as: w.text) {
        let parts = Store.parts(h).map { NSRegularExpression.escapedPattern(for: $0) }
        guard !parts.isEmpty else { continue }
        let pattern = "(?<![A-Za-z0-9])" + parts.joined(separator: "\\s*") + "(?![A-Za-z0-9])"
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
        out = re.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: NSRegularExpression.escapedTemplate(for: w.text))
      }
    }
    return out
  }

  /// "HicksView" or "Hicks view" → ["Hicks", "View"], so either spacing matches
  static func parts(_ s: String) -> [String] {
    var out: [String] = [], cur = ""
    var prev: Character?
    for c in s {
      if c.isWhitespace { if !cur.isEmpty { out.append(cur) }; cur = ""; prev = nil; continue }
      if let p = prev, p.isLowercase, c.isUppercase, !cur.isEmpty { out.append(cur); cur = "" }
      cur.append(c); prev = c
    }
    if !cur.isEmpty { out.append(cur) }
    return out
  }

  /// a misheard form must not be part of the word itself ("Claude" for "Claude Code" would
  /// turn every Claude Code into Claude Code Code)
  static func canMishear(_ h: String, as word: String) -> Bool {
    h.count >= 2 && !word.localizedCaseInsensitiveContains(h) && !h.localizedCaseInsensitiveContains(word)
  }

  /// Claude changed `heard` to a dictionary word: remember it, so next time it is fixed even without Claude.
  func learnHeard(_ fixes: [(heard: String, word: String)], raw: String) {
    for f in fixes {
      let h = f.heard.trimmingCharacters(in: .whitespacesAndNewlines)
      guard h.count >= 3, h.count <= 40, raw.localizedCaseInsensitiveContains(h),
            let i = words.firstIndex(where: { $0.text.caseInsensitiveCompare(f.word.trimmingCharacters(in: .whitespaces)) == .orderedSame }),
            Store.canMishear(h, as: words[i].text),
            !words.contains(where: { $0.text.caseInsensitiveCompare(h) == .orderedSame }),
            !(words[i].heard ?? []).contains(where: { $0.caseInsensitiveCompare(h) == .orderedSame }) else { continue }
      words[i].heard = Array(((words[i].heard ?? []) + [h]).suffix(8))
    }
  }

  func learn(_ new: [String]) {
    let have = Set(words.map { $0.text.lowercased() })
    let fresh = new.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0.count <= 40 && !have.contains($0.lowercased()) }
    if !fresh.isEmpty { words.insert(contentsOf: fresh.prefix(3).map { Word(text: $0, auto: true) }, at: 0) }
  }

  func prune() {
    if keep > 0 {
      let cut = Date().addingTimeInterval(-Double(keep) * 86400)
      if history.contains(where: { $0.date < cut }) { history.removeAll { $0.date < cut } }
    } else if keep == 0, !history.isEmpty { history = [] }
    // recordings are kept only to try again, for a week
    let dir = Store.folder.appendingPathComponent("audio")
    for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
      let m = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
      if m < Date().addingTimeInterval(-7 * 86400) || !history.contains(where: { $0.id.uuidString == f.deletingPathExtension().lastPathComponent }) { try? FileManager.default.removeItem(at: f) }
    }
  }

  func setLogin(_ on: Bool) {
    do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() } catch {}
    atLogin = SMAppService.mainApp.status == .enabled
  }

  func applyLook() {
    NSApp.appearance = appearance == "light" ? NSAppearance(named: .aqua) : appearance == "dark" ? NSAppearance(named: .darkAqua) : nil
    NSApp.setActivationPolicy(inDock ? .regular : .accessory)
  }

  private static let disk = DispatchQueue(label: "local.mytype.save")
  /// waits for the last write, before quitting
  static func flush() { disk.sync {} }
  /// written in the background, in order, so a long history never holds up pasting
  private func save<T: Encodable>(_ v: T, _ name: String) {
    let url = Store.folder.appendingPathComponent(name)
    Store.disk.async {
      let enc = JSONEncoder()
      enc.dateEncodingStrategy = .iso8601
      if let data = try? enc.encode(v) { try? data.write(to: url, options: .atomic) }
    }
  }

  private func load<T: Decodable>(_ name: String) -> T? {
    let dec = JSONDecoder()
    dec.dateDecodingStrategy = .iso8601
    guard let data = try? Data(contentsOf: Store.folder.appendingPathComponent(name)) else { return nil }
    return try? dec.decode(T.self, from: data)
  }
}

/// Numbers for the first page.
struct Insights {
  var words = 0, seconds = 0.0, activeDays = 0, streak = 0, longest = 0
  var perDay: [Date: Int] = [:]
  /// minutes saved, against typing at 30 characters a minute
  var savedHours: Double { max(0, Double(words) / 30 / 60 - seconds / 3600) }
  var perMinute: Int { seconds > 0 ? Int(Double(words) / (seconds / 60)) : 0 }

  init(_ h: [Entry]) {
    let cal = Calendar.current
    for e in h where e.status == .ok {
      words += e.words
      seconds += e.seconds
      perDay[cal.startOfDay(for: e.date), default: 0] += max(1, e.words)
    }
    activeDays = perDay.count
    let days = perDay.keys.sorted()
    var run = 0, prev: Date?
    for d in days {
      run = (prev.map { cal.dateComponents([.day], from: $0, to: d).day == 1 } ?? false) ? run + 1 : 1
      longest = max(longest, run)
      prev = d
    }
    let today = cal.startOfDay(for: Date())
    var d = perDay[today] != nil ? today : cal.date(byAdding: .day, value: -1, to: today)!
    while perDay[d] != nil { streak += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
  }
}

/// The API key lives in the Mac's keychain, never in a file.
enum Keychain {
  private static let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "MY TYPE", kSecAttrAccount as String: "anthropic"]
  /// a test copy (MYTYPE_HOME set) never touches the real key
  private static var testing: Bool { ProcessInfo.processInfo.environment["MYTYPE_HOME"] != nil }
  /// read once, then kept in memory, so each sentence skips the keychain
  private static var cached: String?
  static func get() -> String? {
    if testing { return nil }
    if let cached { return cached }
    var q = base
    q[kSecReturnData as String] = true
    var out: AnyObject?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
    cached = String(data: d, encoding: .utf8)
    return cached
  }
  static func set(_ key: String?) {
    if testing { return }
    cached = nil
    SecItemDelete(base as CFDictionary)
    guard let key, !key.isEmpty else { return }
    var q = base
    q[kSecValueData as String] = Data(key.utf8)
    SecItemAdd(q as CFDictionary, nil)
  }
}
