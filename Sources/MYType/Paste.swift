import AppKit

/// Types text where the cursor is by pasting, then gives the clipboard back.
enum Paste {
  private static func saved() -> [[NSPasteboard.PasteboardType: Data]] {
    (NSPasteboard.general.pasteboardItems ?? []).map { item in
      var d: [NSPasteboard.PasteboardType: Data] = [:]
      for t in item.types { if let v = item.data(forType: t) { d[t] = v } }
      return d
    }
  }
  private static func restore(_ saved: [[NSPasteboard.PasteboardType: Data]]) {
    let pb = NSPasteboard.general
    pb.clearContents()
    let items = saved.map { d -> NSPasteboardItem in
      let it = NSPasteboardItem()
      for (t, v) in d { it.setData(v, forType: t) }
      return it
    }
    if !items.isEmpty { pb.writeObjects(items) }
  }
  private static func press(_ key: CGKeyCode) {
    let src = CGEventSource(stateID: .combinedSessionState)
    let down = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: true)
    let up = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: false)
    down?.flags = .maskCommand
    up?.flags = .maskCommand
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
  }

  /// ⌘Z in the app in front.
  static func undo() { press(6) }

  static func type(_ text: String) {
    let old = saved()
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.setString(text, forType: .string)
    let mine = pb.changeCount
    press(9) // ⌘V
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if pb.changeCount == mine { restore(old) } }
  }

  /// The text selected in the app in front, if any (copies it and puts the clipboard back).
  static func selection() async -> String? {
    let old = saved()
    let pb = NSPasteboard.general
    let before = pb.changeCount
    press(8) // ⌘C
    try? await Task.sleep(nanoseconds: 180_000_000)
    guard pb.changeCount != before else { return nil }
    let s = pb.string(forType: .string)
    restore(old)
    return (s?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : s
  }
}
