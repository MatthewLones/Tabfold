import SwiftUI

struct EntryRow: View {
  let g: Group
  let e: Entry
  var old = false
  var symbol: String {
    if e.recipient != nil { return "arrow.uturn.left" }
    let text = e.title.lowercased()
    let types = [
      ("coffee", "cup.and.saucer.fill"), ("taxi", "car.fill"), ("uber", "car.fill"),
      ("grocer", "cart.fill"), ("apart", "house.fill"), ("rent", "house.fill"),
      ("hotel", "bed.double.fill"), ("dinner", "fork.knife"),
      ("lunch", "takeoutbag.and.cup.and.straw.fill"), ("pizza", "fork.knife"),
      ("breakfast", "fork.knife"),
      ("beer", "wineglass.fill"), ("gas", "fuelpump.fill"), ("train", "train.side.front.car"),
      ("flight", "airplane"), ("utilities", "lightbulb.fill"),
      ("museum", "ticket.fill"),
    ]
    return types.first { text.contains($0.0) }?.1 ?? "creditcard.fill"
  }
  var body: some View {
    HStack(spacing: 12) {
      Badge(symbol, 39).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 3) {
          Text(e.title).strikethrough(old).lineLimit(2).font(
            .system(.body, design: .rounded, weight: .medium))
          if e.agent {
            Image(systemName: "sparkles").foregroundStyle(Style.mint).accessibilityLabel("Agent")
          }
        }
        Text(
          e.recipient.map { g.label(e.payer) + " → " + g.label($0) }
            ?? "Paid by \(e.payer == g.me ? "you" : e.payer)"
        )
        .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
        if old {
          Text("Previous version").font(.caption).foregroundStyle(.secondary)
        } else if e.replaces != nil {
          Text("Edited").font(.caption).foregroundStyle(Style.mint)
        }
      }
      Spacer(minLength: 0)
      Text(g.money(e.amount)).font(.system(.headline, design: .rounded, weight: .semibold))
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65).layoutPriority(1)
    }.padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 68)
      .background(Style.sheet, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
      .opacity(old ? 0.68 : 1).contentShape(Rectangle())
  }
}

struct Timeline: View {
  let g: Group
  var search = ""
  var history = false
  var person: String?
  var filter = 0
  @State private var detail: Entry?
  private func matchingEntries(_ old: Set<String>) -> [Entry] {
    return g.entries.reversed().filter { e in
      if filter == 1 && e.recipient != nil || filter == 2 && e.recipient == nil
        || filter == 3 && e.replaces == nil && !old.contains(e.id)
      {
        return false
      }
      let matches = person.map { $0 == e.payer || e.recipient == $0 || e.shares[$0] != nil } ?? true
      let words =
        [e.title, e.payer, e.author, e.recipient ?? "", g.money(e.amount)] + Array(e.shares.keys)
      return (history || !old.contains(e.id)) && matches
        && (search.trimmed.isEmpty
          || words.joined(separator: " ").localizedCaseInsensitiveContains(search.trimmed))
    }
  }
  var body: some View {
    let old = Set(g.entries.compactMap(\.replaces))
    let visible = matchingEntries(old)
    let days = Dictionary(grouping: visible) { Calendar.current.startOfDay(for: $0.when) }
    LazyVStack(alignment: .leading, spacing: 8) {
      if visible.isEmpty {
        ContentUnavailableView(
          search.isEmpty ? "No entries yet" : "No matches",
          systemImage: search.isEmpty ? "list.bullet" : "magnifyingglass")
      }
      ForEach(days.keys.sorted(by: >), id: \.self) { date in
        Text(date.formatted(.dateTime.month(.abbreviated).day().year()))
          .font(.system(.headline, design: .rounded)).padding(.top, 16).padding(.bottom, 3)
        ForEach(days[date] ?? []) { e in
          Button {
            detail = e
          } label: {
            EntryRow(g: g, e: e, old: old.contains(e.id))
          }.buttonStyle(Press())
        }
      }
    }.padding(.bottom, 14)
      .sheet(item: $detail) { entry in EntryDetail(group: g, entry: entry).sheetStyle() }
  }
}

struct History: View {
  @Environment(Store.self) var store
  @State var search = ""
  @State var filter = 0
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Heading("History")
        if let g = store.current {
          HStack(spacing: 10) {
            Button {
              store.choose(g)
            } label: {
              HStack(spacing: 10) {
                Badge(g.symbol, 40)
                Text(g.name).font(.headline).lineLimit(1)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
              }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(Press()).accessibilityIdentifier("openHistoryGroup")
            Menu {
              ForEach(store.groups) { group in
                Button {
                  store.choose(group, open: false)
                } label: {
                  if group.id == g.id {
                    Label(group.name, systemImage: "checkmark")
                  } else {
                    Label(group.name, systemImage: group.symbol)
                  }
                }
              }
            } label: {
              Image(systemName: "arrow.left.arrow.right").frame(width: 44, height: 44)
                .charcoalButton()
            }.accessibilityLabel("Switch group")
            ShareLink(item: g.csv, subject: Text(g.name + " · Tabfold")) {
              Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).charcoalButton()
            }.accessibilityLabel("Export CSV")
          }
          TextField("Find a bill or payer", text: $search).field()
          Picker("Entry type", selection: $filter) {
            Text("All").tag(0)
            Text("Expenses").tag(1)
            Text("Payments").tag(2)
            Text("Edits").tag(3)
          }.pickerStyle(.segmented)
          Timeline(g: g, search: search, history: true, filter: filter).id(g.id)
        } else {
          ContentUnavailableView(
            "No groups yet", systemImage: "clock.arrow.circlepath",
            description: Text("Your expenses and payments will appear here."))
        }
      }.padding(.horizontal, 20)
    }.scrollDismissesKeyboard(.interactively).refreshable { await store.refresh() }
      .onChange(of: store.current?.id) { _, _ in
        search = ""
        filter = 0
      }
      .sensoryFeedback(.selection, trigger: filter)
  }
}
