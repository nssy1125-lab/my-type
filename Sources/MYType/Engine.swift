import AppKit
import AVFoundation
import SwiftUI

/// Puts it together: keys → microphone → Whisper → Claude → typed where the cursor is.
final class Engine: ObservableObject {
  let store: Store
  let keys = Keys()
  let listener = Listener()
  let recorder = Recorder()
  let hud = HUD()
  let answer = AnswerPanel()
  @Published var problem: String?
  @Published var loading = true
  @Published var trusted = AXIsProcessTrusted()
  private var mode = Mode.dictate
  private var app = ("", "")
  private var recording = false

  init(store: Store) {
    self.store = store
    keys.shortcuts = { [weak store] in store?.shortcuts ?? [:] }
    keys.onStart = { [weak self] m in self?.begin(m) }
    keys.onSwitch = { [weak self] m in self?.mode = m; self?.hud.mode(m) }
    keys.onFinish = { [weak self] in self?.end() }
    keys.onCancel = { [weak self] in self?.cancel() }
    NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.keys.clicked() }
    listener.onState = { [weak self] s in DispatchQueue.main.async { self?.loading = s != nil; self?.problem = s?.contains("载入") == true ? nil : s } }
  }

  func start() {
    if ProcessInfo.processInfo.environment["MYTYPE_HOME"] != nil { loading = false; return }
    listener.start()
    AVCaptureDevice.requestAccess(for: .audio) { _ in }
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    trusted = AXIsProcessTrustedWithOptions(opts)
    tryKeys()
  }

  /// the keyboard can only be watched once the Mac allows it; keep asking quietly
  private func tryKeys() {
    keys.start()
    trusted = AXIsProcessTrusted()
    if !keys.running || !trusted { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.tryKeys() } }
  }

  // MARK: talking

  func begin(_ m: Mode) {
    guard !recording else { return }
    mode = m
    let f = NSWorkspace.shared.frontmostApplication
    app = (f?.localizedName ?? "", f?.bundleIdentifier ?? "")
    if store.sounds { Sound.play("Tink") }
    do { try recorder.start(device: store.microphone) } catch { hud.say(error.localizedDescription, for: 2.5); return }
    recording = true
    if store.hasKey { AI.warm() }
    if store.muteWhileTalking { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { if self.recording { Devices.muteOutput(true) } } }
    hud.listen(mode: m) { [weak self] in self?.recorder.level ?? 0 }
  }

  func cancel() {
    guard recording else { return }
    recording = false
    recorder.stop(to: nil)
    Devices.muteOutput(false)
    hud.hide()
  }

  func end() {
    guard recording else { return }
    recording = false
    let entry = Entry(mode: mode, status: .ok, text: "", seconds: 0, app: app.0, bundle: app.1)
    let wav = Store.audio(entry.id)
    var e = entry
    e.seconds = recorder.stop(to: wav)
    Devices.muteOutput(false)
    if store.sounds { Sound.play("Pop") }
    if e.seconds < 0.4 { hud.hide(); try? FileManager.default.removeItem(at: wav); return }
    Task { await process(e, wav: wav, fresh: true) }
  }

  func retry(_ e: Entry) {
    let wav = Store.audio(e.id)
    guard FileManager.default.fileExists(atPath: wav.path) else { return }
    var e = e
    e.status = .ok; e.error = nil
    Task { await process(e, wav: wav, fresh: false) }
  }

  /// Tidies an earlier dictation again from what Whisper heard, with today's rules;
  /// the result replaces it in the history and goes to the clipboard.
  @MainActor
  func retidy(_ e: Entry) {
    guard e.mode == .dictate, !e.raw.isEmpty, store.hasKey else { return }
    let kind = store.kind(bundle: e.bundle)
    let ctx = AI.Context(app: e.app.isEmpty ? "其他 App" : e.app, kind: kind, tone: store.tone(kind), style: store.style, words: store.words.map(\.prompt))
    hud.say("整理中…")
    Task { @MainActor in
      var e = e
      do {
        let t1 = Date()
        let r = try await AI.tidy(store.fixHeard(e.raw), ctx, accurate: store.accurate)
        e.ms?["ai"] = Int(Date().timeIntervalSince(t1) * 1000)
        e.text = Layout.lists(store.fixHeard(r.text))
        e.status = .ok; e.error = nil
        finish(e, fresh: false, paste: true, note: nil)
      } catch {
        hud.say("没整理：\(error.localizedDescription)", for: 2.5)
      }
    }
  }

  @MainActor
  private func process(_ start: Entry, wav: URL, fresh: Bool) async {
    var e = start
    let selected = e.mode == .ask && fresh ? await Paste.selection() : nil
    hud.say(e.mode == .ask ? "想一下…" : "听写中…")
    let raw: String
    let t0 = Date()
    do { raw = try await hear(wav) } catch {
      e.status = .failed; e.error = error.localizedDescription
      return finish(e, fresh: fresh, note: error.localizedDescription)
    }
    e.raw = raw
    e.ms = ["hear": Int(Date().timeIntervalSince(t0) * 1000)]
    if raw.isEmpty { e.status = .silent; return finish(e, fresh: fresh, note: "没听到声音") }

    // spoken commands that need no Claude: undo, new line, new paragraph
    if e.mode == .dictate && fresh, let cmd = Command(raw) {
      try? FileManager.default.removeItem(at: wav)
      switch cmd {
      case .undo: Paste.undo(); hud.say("已撤销", for: 1.2)
      case .text(let s): Paste.type(s); hud.hide()
      }
      return
    }

    let kind = store.kind(bundle: e.bundle)
    let ctx = AI.Context(app: e.app.isEmpty ? "其他 App" : e.app, kind: kind, tone: store.tone(kind), style: store.style, words: store.words.map(\.prompt))
    switch e.mode {
    case .dictate:
      // a short, clean phrase is pasted at once: nothing for Claude to tidy
      if !store.hasKey || Command.plain(raw) { e.text = store.fixHeard(Command.punctuate(raw)); return finish(e, fresh: fresh, paste: true, note: nil) }
      hud.say("整理中…")
      do {
        let t1 = Date()
        let r = try await AI.tidy(store.fixHeard(raw), ctx, accurate: store.accurate)
        e.ms?["ai"] = Int(Date().timeIntervalSince(t1) * 1000)
        e.text = Layout.lists(store.fixHeard(r.text))
        store.learnHeard(r.fixes, raw: raw)
        store.learn(r.newWords)
        finish(e, fresh: fresh, paste: true, note: nil)
      } catch {
        e.text = raw
        finish(e, fresh: fresh, paste: true, note: "没整理：\(error.localizedDescription)")
      }
    case .translate:
      hud.say("翻译中…")
      do {
        let t1 = Date()
        e.text = try await AI.translate(raw, ctx, targets: store.targets, accurate: store.accurate)
        e.ms?["ai"] = Int(Date().timeIntervalSince(t1) * 1000)
        finish(e, fresh: fresh, paste: true, note: nil)
      } catch {
        e.status = .failed; e.error = error.localizedDescription
        finish(e, fresh: fresh, note: "翻译不了：\(error.localizedDescription)")
      }
    case .ask:
      e.question = raw
      do {
        let t1 = Date()
        let r = try await AI.ask(raw, selected: selected, ctx)
        e.ms?["ai"] = Int(Date().timeIntervalSince(t1) * 1000)
        e.text = r.text
        if r.replace { finish(e, fresh: fresh, paste: true, note: nil) }
        else { finish(e, fresh: fresh, note: nil); answer.show(question: raw, answer: r.text) }
      } catch {
        e.status = .failed; e.error = error.localizedDescription
        finish(e, fresh: fresh, note: error.localizedDescription)
      }
    }
  }

  @MainActor
  private func finish(_ e: Entry, fresh: Bool, paste: Bool = false, note: String?) {
    if fresh { store.add(e) } else { store.replace(e) }
    if e.status == .ok { try? FileManager.default.removeItem(at: Store.audio(e.id)) }
    if paste && fresh { Paste.type(e.text) }
    else if paste { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(e.text, forType: .string) }
    if let note { hud.say(note, for: 2.5) } else if !fresh && paste { hud.say("已复制", for: 1.2) } else { hud.hide() }
  }

  private func hear(_ wav: URL) async throws -> String {
    try await withCheckedThrowingContinuation { c in
      listener.hear(wav, language: store.language == "auto" ? "" : store.language, prompt: store.whisperPrompt, whisper: store.whisperMode) { c.resume(with: $0) }
    }
  }
}

// MARK: - the pill at the bottom of the screen

final class HUD {
  private let panel: NSPanel
  private let model = HUDModel()
  private var timer: Timer?
  private var hideWork: DispatchWorkItem?

  init() {
    panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 48), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    panel.contentView = NSHostingView(rootView: HUDView(model: model))
  }

  private func place() {
    guard let s = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame else { return }
    panel.setFrameOrigin(NSPoint(x: s.midX - 160, y: s.minY + 24))
    panel.orderFrontRegardless()
  }

  func listen(mode: Mode, level: @escaping () -> Float) {
    hideWork?.cancel()
    model.text = nil
    model.mode = mode
    model.level = 0
    place()
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: 1 / 24, repeats: true) { [weak self] _ in self?.model.level = level() }
  }

  func mode(_ m: Mode) { model.mode = m }

  func say(_ s: String, for secs: Double? = nil) {
    timer?.invalidate()
    hideWork?.cancel()
    model.text = s
    place()
    if let secs {
      let w = DispatchWorkItem { [weak self] in self?.hide() }
      hideWork = w
      DispatchQueue.main.asyncAfter(deadline: .now() + secs, execute: w)
    }
  }

  func hide() {
    timer?.invalidate()
    panel.orderOut(nil)
  }
}

final class HUDModel: ObservableObject {
  @Published var text: String?
  @Published var level: Float = 0
  @Published var mode = Mode.dictate
}

struct HUDView: View {
  @ObservedObject var model: HUDModel
  var body: some View {
    HStack(spacing: 8) {
      if let t = model.text {
        ProgressView().controlSize(.mini).tint(.white).opacity(t.hasSuffix("…") ? 1 : 0).frame(width: t.hasSuffix("…") ? 12 : 0)
        Text(t).font(.system(size: 13, weight: .medium)).lineLimit(1)
      } else {
        if model.mode != .dictate {
          Text(model.mode == .translate ? "翻译" : "提问").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(Color.white.opacity(0.18)))
        }
        HStack(spacing: 3) {
          ForEach(0..<9, id: \.self) { i in
            let v = CGFloat(min(1, model.level * 14)) * [0.35, 0.6, 0.85, 1, 0.9, 1, 0.8, 0.55, 0.35][i]
            Capsule().fill(Color.white).frame(width: 3, height: 4 + 18 * v)
          }
        }.animation(.linear(duration: 0.06), value: model.level)
      }
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 18)
    .frame(height: 38)
    .background(Capsule().fill(Color.black.opacity(0.86)))
    .overlay(Capsule().stroke(Color.white.opacity(0.12)))
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

// MARK: - the answer to 随便问

final class AnswerPanel {
  private var panel: NSPanel?
  func show(question: String, answer: String) {
    let p = panel ?? NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 320), styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel, .utilityWindow], backing: .buffered, defer: true)
    p.titlebarAppearsTransparent = true
    p.titleVisibility = .hidden
    p.isFloatingPanel = true
    p.level = .floating
    p.isReleasedWhenClosed = false
    p.contentView = NSHostingView(rootView: AnswerView(question: question, answer: answer, close: { [weak p] in p?.orderOut(nil) }))
    if panel == nil, let s = NSScreen.main?.visibleFrame { p.setFrameOrigin(NSPoint(x: s.maxX - 440, y: s.maxY - 340)) }
    panel = p
    p.orderFrontRegardless()
  }
}

struct AnswerView: View {
  let question: String, answer: String
  var close: () -> Void
  @State private var copied = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(question).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(3)
      ScrollView { Text(.init(answer)).font(.system(size: 14)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
      HStack {
        Button(copied ? "已复制" : "复制") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(answer, forType: .string); copied = true }
        Button("贴上") { close(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { Paste.type(answer) } }
        Spacer()
        Button("关闭", action: close).keyboardShortcut(.cancelAction)
      }
    }
    .padding(.horizontal, 18).padding(.bottom, 16).padding(.top, 30)
  }
}

/// A safety net for when Claude leaves a 「第一…第二…」 all on one line.
enum Layout {
  private static let marker = try! NSRegularExpression(pattern: "第[一二三四五六七八九十]+(?:点|条|个是|[，、：:,])")

  static func lists(_ t: String) -> String {
    guard !t.contains("\n") else { return t }
    let ns = t as NSString
    let hits = marker.matches(in: t, range: NSRange(location: 0, length: ns.length)).map(\.range.location).filter { $0 > 0 }
    guard hits.count >= 2 else { return t }
    var out = t
    for at in hits.reversed() {
      let i = String.Index(utf16Offset: at, in: out)
      // drop the comma or space just before, then break the line
      var cut = i
      while cut > out.startIndex, "，,、 ；;".contains(out[out.index(before: cut)]) { cut = out.index(before: cut) }
      out.replaceSubrange(cut..<i, with: "\n")
    }
    return out
  }
}

/// Things said that are instructions, not text to type.
enum Command {
  case undo, text(String)

  private static func bare(_ s: String) -> String {
    s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
  }

  init?(_ raw: String) {
    switch Command.bare(raw) {
    case "撤销", "撤回", "撤销上一句", "删掉刚才那句", "删掉刚刚那句", "删掉上一句", "删除上一句", "undo": self = .undo
    case "换行", "下一行", "newline": self = .text("\n")
    case "新段落", "另起一段", "分段", "newparagraph": self = .text("\n\n")
    default: return nil
    }
  }

  /// short and with nothing to clean up, so it can skip Claude
  static func plain(_ raw: String) -> Bool {
    let b = bare(raw)
    let fillers = ["嗯", "呃", "啊", "诶", "欸", "那个", "就是", "然后", "不是", "不对", "um", "uh"]
    return !b.isEmpty && b.count <= 5 && !fillers.contains { b.contains($0) }
  }

  /// Whisper writes English punctuation; Chinese text gets Chinese punctuation
  static func punctuate(_ raw: String) -> String {
    let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard t.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) else { return t }
    let map: [Character: Character] = [",": "，", "?": "？", "!": "！", ":": "："]
    var out = String(t.map { map[$0] ?? $0 })
    if out.hasSuffix(".") { out.removeLast(); out += "。" }  // not 3.5 inside the text
    return out
  }
}
