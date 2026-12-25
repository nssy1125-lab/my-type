import AppKit
import SwiftUI

@main
struct Main {
  static func main() {
    // MYType --hear file.wav: only the listening part, to check it works
    if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--hear" { return Check.hear(CommandLine.arguments[2]) }
    if CommandLine.arguments.count == 2, CommandLine.arguments[1] == "--check-text" { return Check.text() }
    let app = NSApplication.shared
    let d = AppDelegate()
    app.delegate = d
    app.run()
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  var store: Store!
  var engine: Engine!
  var item: NSStatusItem!
  var window: NSWindow?

  func applicationDidFinishLaunching(_ n: Notification) {
    store = Store()
    engine = Engine(store: store)
    store.applyLook()
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "MY TYPE")
    let m = NSMenu()
    m.addItem(withTitle: "打开 MY TYPE", action: #selector(openWindow), keyEquivalent: "").target = self
    m.addItem(.separator())
    m.addItem(withTitle: "结束 MY TYPE", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.menu = m
    engine.start()
    openWindow()
  }

  func applicationWillTerminate(_ n: Notification) {
    Store.flush()
    engine.listener.stop()
    Devices.muteOutput(false)
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    openWindow()
    return true
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  @objc func openWindow() {
    if window == nil {
      let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 800), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
      w.titlebarAppearsTransparent = true
      w.titleVisibility = .hidden
      w.title = "MY TYPE"
      w.isMovableByWindowBackground = true
      w.minSize = NSSize(width: 960, height: 640)
      w.isReleasedWhenClosed = false
      w.contentView = NSHostingView(rootView: Root().environmentObject(store).environmentObject(engine))
      w.center()
      w.setFrameAutosaveName("main")
      window = w
    }
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }
}

enum Check {
  /// misheard words and the list safety net, on a test copy only (MYTYPE_HOME)
  @MainActor static func text() {
    guard ProcessInfo.processInfo.environment["MYTYPE_HOME"] != nil else { return print("要设 MYTYPE_HOME，不碰真的词典") }
    let s = Store()
    print("词典读进来 \(s.words.count) 个")
    s.words = [Word(text: "Higgsfield", auto: false, heard: ["HicksView", "Higgs field"]), Word(text: "Claude Code", auto: false)]
    var bad = 0
    func expect(_ got: String, _ want: String) { if got != want { bad += 1; print("✗ \(got.debugDescription)\n  要 \(want.debugDescription)") } }
    expect(s.fixHeard("我用 HicksView 做的"), "我用 Higgsfield 做的")
    expect(s.fixHeard("hicks view 很好用，higgs field MCP 也是"), "Higgsfield 很好用，Higgsfield MCP 也是")
    expect(s.fixHeard("HicksViewer 不要改"), "HicksViewer 不要改")
    s.learnHeard([(heard: "Hixfield", word: "higgsfield"), (heard: "不在原话里", word: "Higgsfield"), (heard: "Claude", word: "Claude Code")], raw: "我讲 Hixfield 跟 Claude")
    expect(s.words[0].heard?.joined(separator: ",") ?? "", "HicksView,Higgs field,Hixfield")
    expect(s.words[1].heard?.joined(separator: ",") ?? "", "")
    expect(s.fixHeard("Claude Code 跟 Higgsfield"), "Claude Code 跟 Higgsfield")
    expect(Layout.lists("要改三个地方：第一，标题太长；第二，颜色太暗；第三，按钮要放大"), "要改三个地方：\n第一，标题太长\n第二，颜色太暗\n第三，按钮要放大")
    expect(Layout.lists("我第一次用，觉得不错"), "我第一次用，觉得不错")
    expect(Layout.lists("已经分好\n1. 一\n2. 二"), "已经分好\n1. 一\n2. 二")
    print(bad == 0 ? "全部通过" : "\(bad) 个不对")
  }

  static func hear(_ path: String) {
    let l = Listener()
    let done = DispatchSemaphore(value: 0)
    l.onState = { s in
      FileHandle.standardError.write(Data("\(s ?? "ready")\n".utf8))
      guard s == nil else { return }
      let t = Date()
      l.hear(URL(fileURLWithPath: path), language: "zh", prompt: "以下是简体中文，可能夹杂英文：Claude、Seedance。") { r in
        print(String(format: "%.2fs ", Date().timeIntervalSince(t)) + ((try? r.get()) ?? "错误：\(r)"))
        done.signal()
      }
    }
    l.start()
    while done.wait(timeout: .now() + 0.05) == .timedOut { RunLoop.main.run(until: Date() + 0.05) }
    l.stop()
  }
}
