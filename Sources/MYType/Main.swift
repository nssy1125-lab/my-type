import AppKit
import SwiftUI

@main
struct Main {
  static func main() {
    // MYType --hear file.wav: only the listening part, to check it works
    if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--hear" { return Check.hear(CommandLine.arguments[2]) }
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
