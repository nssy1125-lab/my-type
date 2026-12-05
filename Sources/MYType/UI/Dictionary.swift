import SwiftUI

struct DictionaryView: View {
  @EnvironmentObject var store: Store
  @State private var filter = 0
  @State private var searching = false
  @State private var query = ""
  @State private var editing: Word?
  @State private var adding = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 26) {
        HStack {
          BigTitle(text: "词典")
          Spacer()
          PillButton(title: "新词") { adding = true }
        }.padding(.top, 48)
        HStack {
          Tabs(items: [(0, "所有", nil), (1, "自动添加", "sparkle"), (2, "手动添加", "pencil")], pick: $filter)
          Spacer()
          if searching {
            TextField("搜索", text: $query).textFieldStyle(.plain).font(.system(size: 16)).padding(.horizontal, 16).frame(width: 220, height: 44)
              .background(Capsule().fill(Color.well))
          }
          Button { searching.toggle(); if !searching { query = "" } } label: {
            Image(systemName: searching ? "xmark" : "magnifyingglass").font(.system(size: 17)).foregroundStyle(Color.ink).frame(width: 48, height: 48).background(Circle().fill(Color.well))
          }.buttonStyle(.plain)
        }
        let shown = store.words.filter { (filter == 0 || (filter == 1) == $0.auto) && (query.isEmpty || $0.text.localizedCaseInsensitiveContains(query)) }
        if shown.isEmpty {
          VStack(spacing: 12) {
            Text("还没有词汇").font(.system(size: 26, weight: .bold)).foregroundStyle(Color.ink)
            Text(filter == 1 ? "讲到词典还没有的人名、品牌或工具时，会自动加进来。" : "您可以手动将独特的名称和词汇添加到您的个人词典中。").font(.system(size: 17)).foregroundStyle(Color.dim)
          }.frame(maxWidth: .infinity).padding(.top, 140)
        } else {
          LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
            ForEach(shown) { w in WordCard(word: w, edit: { editing = w }) }
          }
        }
      }
      .padding(.horizontal, 44).padding(.bottom, 40)
    }
    .sheet(isPresented: $adding) { WordSheet(word: nil) }
    .sheet(item: $editing) { WordSheet(word: $0) }
  }
}

struct WordCard: View {
  @EnvironmentObject var store: Store
  let word: Word
  var edit: () -> Void
  @State private var hover = false
  var body: some View {
    HStack(spacing: 14) {
      Image(systemName: word.auto ? "sparkle" : "pencil").font(.system(size: 15, weight: .bold)).foregroundStyle(word.auto ? Color.mint : Color.dim)
      Text(word.text).font(.system(size: 18)).foregroundStyle(Color.ink).lineLimit(1)
      Spacer()
      if hover {
        Button { store.words.removeAll { $0.id == word.id } } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.dim) }.buttonStyle(.plain).help("从词典删掉")
      }
    }
    .padding(.horizontal, 20).frame(height: 58)
    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.card))
    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.line))
    .contentShape(Rectangle())
    .onHover { hover = $0 }
    .onTapGesture(perform: edit)
  }
}

struct WordSheet: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  let word: Word?
  @State private var text = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text(word == nil ? "新词" : "修改").font(.system(size: 24, weight: .bold))
      Text("人名、品牌、工具，照你想要的写法打进来。听写和整理都会照这个写。").font(.system(size: 14)).foregroundStyle(Color.dim)
      TextField("例如：Seedance", text: $text).textFieldStyle(.roundedBorder).font(.system(size: 16)).onSubmit(save)
      HStack {
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("存起来", action: save).keyboardShortcut(.defaultAction).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
      }
    }
    .padding(26).frame(width: 420)
    .onAppear { text = word?.text ?? "" }
  }
  private func save() {
    let t = text.trimmingCharacters(in: .whitespaces)
    guard !t.isEmpty else { return }
    if let word, let i = store.words.firstIndex(where: { $0.id == word.id }) { store.words[i].text = t; store.words[i].auto = false }
    else if !store.words.contains(where: { $0.text.lowercased() == t.lowercased() }) { store.words.insert(Word(text: t, auto: false), at: 0) }
    dismiss()
  }
}
