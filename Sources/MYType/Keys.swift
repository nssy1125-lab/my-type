import AppKit

/// Watches the keyboard for the shortcuts. Hold to talk and let go to finish;
/// a quick tap keeps listening until the next tap. Used with any other key, it was just a shortcut.
final class Keys {
  var shortcuts: () -> [Mode: [Combo]] = { [:] }
  var onStart: ((Mode) -> Void)?
  var onSwitch: ((Mode) -> Void)?
  var onFinish: (() -> Void)?
  var onCancel: (() -> Void)?
  /// while set, the keys are being recorded for a new shortcut instead
  var capture: ((Set<Key>, Bool) -> Void)?

  private var tap: CFMachPort?
  private var held = Set<Key>()
  private var peak = Set<Key>()
  private enum Phase { case idle, pending(Mode), talking(Mode, Date), handsFree(Mode) }
  private var phase = Phase.idle
  private var pendingWork: DispatchWorkItem?

  var running: Bool { tap != nil }

  func start() {
    guard tap == nil else { return }
    let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
    let me = Unmanaged.passUnretained(self).toOpaque()
    tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: CGEventMask(mask), callback: { _, type, event, ref in
      let keys = Unmanaged<Keys>.fromOpaque(ref!).takeUnretainedValue()
      if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let t = keys.tap { CGEvent.tapEnable(tap: t, enable: true) }
        return Unmanaged.passUnretained(event)
      }
      return keys.handle(type, event) ? nil : Unmanaged.passUnretained(event)
    }, userInfo: me)
    guard let tap else { return }
    let src = CFMachPortCreateRunLoopSource(nil, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
  }

  private func all() -> [(Mode, Combo)] {
    shortcuts().flatMap { m, combos in combos.map { (m, $0) } }
  }
  private func match(_ set: Set<Key>) -> Mode? {
    // translate and ask before dictate, so the longer combo wins
    for m in [Mode.ask, .translate, .dictate] { if all().contains(where: { $0.0 == m && Set($0.1) == set }) { return m } }
    return nil
  }
  private var shortcutKeys: Set<Key> { Set(all().flatMap(\.1)) }

  /// true swallows the event
  private func handle(_ type: CGEventType, _ e: CGEvent) -> Bool {
    let key = Key(code: UInt16(e.getIntegerValueField(.keyboardEventKeycode)))
    var down: Bool
    switch type {
    case .flagsChanged:
      guard let bit = Key.bits[key.code] else { return false }
      down = e.flags.rawValue & bit != 0
    case .keyDown: down = true
    case .keyUp: down = false
    default: return false
    }
    let isRepeat = type == .keyDown && e.getIntegerValueField(.keyboardEventAutorepeat) != 0

    if let capture {
      if down { held.insert(key); peak.formUnion(held) } else { held.remove(key) }
      let done = held.isEmpty && !peak.isEmpty
      capture(peak, done)
      if done { peak = [] }
      return true
    }

    // Esc stops listening without typing anything
    if key == .escape, down {
      if case .idle = phase { return false }
      cancel()
      return true
    }

    let ours = key.isModifier || shortcutKeys.contains(key)
    if !ours {
      // another key while the shortcut is held: it was Ctrl+C or the like
      if down, !held.isEmpty {
        switch phase {
        case .pending, .talking: cancel()
        default: break
        }
      }
      return false
    }

    if isRepeat { return !key.isModifier && heldMatches }
    if down { held.insert(key) } else { held.remove(key) }
    let m = match(held)
    var swallow = !key.isModifier && (m != nil || heldMatches || !down && swallowUps.contains(key))
    if swallow && down { swallowUps.insert(key) }
    if !down && swallowUps.contains(key) { swallowUps.remove(key); swallow = true }

    switch phase {
    case .idle:
      if down, let m {
        phase = .pending(m)
        let w = DispatchWorkItem { [weak self] in
          guard let self, case .pending(let mode) = self.phase else { return }
          self.phase = .talking(mode, Date())
          self.onStart?(mode)
        }
        pendingWork = w
        // a lone modifier waits a moment, in case it is the start of Ctrl+C
        DispatchQueue.main.asyncAfter(deadline: .now() + (key.isModifier ? 0.15 : 0), execute: w)
      }
    case .pending:
      if down, let m { phase = .pending(m) }
      else if !down, held.isEmpty || m == nil {
        // tapped and let go before it started: keep listening hands-free
        pendingWork?.cancel()
        if case .pending(let mode) = phase {
          phase = .handsFree(mode)
          onStart?(mode)
        }
      }
    case .talking(let mode, let since):
      if down, let m, m != mode { phase = .talking(m, since); onSwitch?(m) }
      else if !down, !held.contains(where: { k in all().contains { $0.0 == mode && $0.1.contains(k) } }) || held.isEmpty {
        if Date().timeIntervalSince(since) < 0.35 { phase = .handsFree(mode) }
        else { phase = .idle; onFinish?() }
      }
    case .handsFree:
      if down, m != nil { phase = .idle; onFinish?(); swallow = !key.isModifier }
    }
    return swallow
  }

  private var swallowUps = Set<Key>()
  private var heldMatches: Bool { match(held) != nil }

  /// a mouse click while the key is held: it was Ctrl-click
  func clicked() {
    guard !held.isEmpty else { return }
    switch phase {
    case .pending, .talking: cancel()
    default: break
    }
  }

  func cancel() {
    pendingWork?.cancel()
    let was = phase
    phase = .idle
    if case .idle = was { return }
    if case .pending = was { return }
    onCancel?()
  }
}
