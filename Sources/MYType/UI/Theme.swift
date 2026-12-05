import AppKit
import SwiftUI

extension Color {
  init(light: UInt32, dark: UInt32) {
    self.init(nsColor: NSColor(name: nil) { a in
      let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
      return NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    })
  }
  static let side = Color(light: 0xF6F6F7, dark: 0x1C1C1E)
  static let page = Color(light: 0xFFFFFF, dark: 0x141416)
  static let card = Color(light: 0xFFFFFF, dark: 0x232326)
  static let well = Color(light: 0xF5F5F6, dark: 0x1E1E21)
  static let pick = Color(light: 0xE9E9EB, dark: 0x2E2E32)
  static let line = Color(light: 0xEDEDEF, dark: 0x2F2F33)
  static let ink = Color(light: 0x111111, dark: 0xF2F2F2)
  static let dim = Color(light: 0x6E6E73, dark: 0x9A9AA0)
  static let key = Color(light: 0x2F6BF6, dark: 0x4A82FF)
  static let mint = Color(light: 0x1CC6A3, dark: 0x2AD7B3)
}

/// The faint dots behind the cards.
struct Dots: View {
  var body: some View {
    Canvas { c, size in
      let step: CGFloat = 12
      for x in stride(from: 0, through: size.width, by: step) {
        for y in stride(from: 0, through: size.height, by: step) { c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(Color.dim.opacity(0.13))) }
      }
    }
    .allowsHitTesting(false)
  }
}

struct Card<C: View>: View {
  var padding: CGFloat = 26
  @ViewBuilder var content: C
  var body: some View {
    content
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.card))
      .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.line, lineWidth: 1))
      .shadow(color: .black.opacity(0.03), radius: 10, y: 3)
  }
}

struct Chip: View {
  let text: String
  var body: some View {
    Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.ink)
      .padding(.horizontal, 12).frame(height: 34)
      .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.card))
      .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.line, lineWidth: 1))
  }
}

/// The rounded tab switch: 全部 / 听写 / …
struct Tabs<T: Hashable>: View {
  let items: [(T, String, String?)]
  @Binding var pick: T
  var body: some View {
    HStack(spacing: 2) {
      ForEach(items, id: \.0) { item in
        Button { pick = item.0 } label: {
          HStack(spacing: 6) {
            if let icon = item.2 { Image(systemName: icon).foregroundStyle(icon == "sparkle" ? Color.mint : Color.dim) }
            Text(item.1)
          }
          .font(.system(size: 16, weight: .medium)).foregroundStyle(pick == item.0 ? Color.ink : Color.dim)
          .padding(.horizontal, 16).frame(height: 40)
          .background(Capsule().fill(pick == item.0 ? Color.card : .clear).shadow(color: .black.opacity(pick == item.0 ? 0.06 : 0), radius: 3, y: 1))
          .contentShape(Capsule())
        }.buttonStyle(.plain)
      }
    }
    .padding(4).background(Capsule().fill(Color.well))
  }
}

struct BigTitle: View {
  let text: String
  var body: some View { Text(text).font(.system(size: 44, weight: .heavy)).foregroundStyle(Color.ink) }
}

struct PillButton: View {
  let title: String
  var dark = true
  var action: () -> Void
  var body: some View {
    Button(action: action) {
      Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(dark ? Color.page : Color.ink)
        .padding(.horizontal, 20).frame(height: 44)
        .background(Capsule().fill(dark ? Color.ink : Color.card))
        .overlay(Capsule().stroke(dark ? .clear : Color.line))
        .contentShape(Capsule())
    }.buttonStyle(.plain)
  }
}

/// A big dropdown box like the ones in Typeless' settings.
struct Dropdown<T: Hashable>: View {
  let options: [(T, String)]
  @Binding var value: T
  var width: CGFloat = 300
  var body: some View {
    Menu {
      ForEach(options, id: \.0) { o in Button { value = o.0 } label: { if o.0 == value { Label(o.1, systemImage: "checkmark") } else { Text(o.1) } } }
    } label: {
      HStack {
        Text(options.first { $0.0 == value }?.1 ?? "").font(.system(size: 16)).foregroundStyle(Color.ink).lineLimit(1)
        Spacer()
        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
      }
      .padding(.horizontal, 16).frame(width: width, height: 48)
      .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.card))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.line, lineWidth: 1.5))
      .contentShape(Rectangle())
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
  }
}

struct Switch: View {
  @Binding var on: Bool
  var body: some View { Toggle("", isOn: $on).toggleStyle(.switch).tint(Color.key).controlSize(.large).labelsHidden() }
}
