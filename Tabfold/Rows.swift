import SwiftUI
import UniformTypeIdentifiers

struct EntryRow: View {
  let g: Group
  let e: Entry
  var old = false
  var symbol: String {
    if let icon = e.icon, Badge.glyphs[icon] != nil { return icon }
    if e.kind == .income { return "transfer" }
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
    HStack(spacing: 10) {
      Badge(symbol, 25).frame(width: 38, height: 38)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 3) {
          Text(e.recipient == nil || e.kind == .transfer ? e.title : "Reimbursement").strikethrough(
            old
          ).lineLimit(2).font(.face(16, .semibold))
          if e.agent {
            Image(systemName: "sparkles").foregroundStyle(Style.blue).accessibilityLabel("Agent")
          }
        }
        (Text(
          e.kind == .income ? "Received by " : e.recipient == nil ? "Paid by " : "Transferred by "
        ).font(.footnote)
          + Text(e.payer + (e.payer == g.me ? " (me)" : "")).font(.footnote))
          .foregroundStyle(Style.muted).lineLimit(2)
        if old {
          Text("Previous version").font(.caption).foregroundStyle(.secondary)
        } else if e.replaces != nil {
          Text("Edited").font(.caption).foregroundStyle(Style.blue)
        }
      }
      Spacer(minLength: 0)
      Text((e.kind == .income ? "+" : "") + g.money(e.amount)).foregroundStyle(
        e.kind == .income ? Style.mint : .white
      ).font(.system(.body, design: .rounded, weight: .bold))
        .lineLimit(1).minimumScaleFactor(0.65).layoutPriority(1)
    }.padding(.horizontal, 14).padding(.vertical, 11).frame(minHeight: 66)
      .background(Style.sheet, in: RoundedRectangle(cornerRadius: 17))
      .opacity(old ? 0.68 : 1).contentShape(Rectangle())
  }
}

struct Timeline: View {
  let g: Group
  var search = ""
  var person: String?
  @State private var detail: Entry?
  private func matchingEntries(_ old: Set<String>) -> [Entry] {
    return g.entries.reversed().filter { e in
      let matches = person.map { $0 == e.payer || e.recipient == $0 || e.shares[$0] != nil } ?? true
      let words =
        [e.title, e.payer, e.author, e.recipient ?? "", g.money(e.amount)] + Array(e.shares.keys)
      return !old.contains(e.id) && matches
        && (search.trimmed.isEmpty
          || words.joined(separator: " ").localizedCaseInsensitiveContains(search.trimmed))
    }
  }
  var body: some View {
    let old = Set(g.entries.compactMap(\.replaces))
    let visible = matchingEntries(old)
    let days = Dictionary(grouping: visible) { Calendar.current.startOfDay(for: $0.when) }
    let order = days.keys.sorted(by: >)
    LazyVStack(alignment: .leading, spacing: 6) {
      if visible.isEmpty {
        ContentUnavailableView(
          search.isEmpty ? "No entries yet" : "No matches",
          systemImage: search.isEmpty ? "list.bullet" : "magnifyingglass")
      }
      ForEach(order, id: \.self) { date in
        Text(date.formatted(.dateTime.month(.abbreviated).day().year()))
          .font(.face(13, .semibold)).foregroundStyle(Style.muted)
          .padding(.top, date == order.first ? 16 : 12).padding(.bottom, 2)
        VStack(spacing: 0) {
          let entries = days[date] ?? []
          ForEach(entries) { e in
            if e.id != entries.first?.id {
              Rectangle().fill(.white.opacity(0.09)).frame(height: 1).padding(.leading, 62)
            }
            Button {
              detail = e
            } label: {
              EntryRow(g: g, e: e)
            }.buttonStyle(Press())
          }
        }.background(Style.sheet, in: RoundedRectangle(cornerRadius: 17))
      }
    }.padding(.bottom, 14)
      .sheet(item: $detail) { entry in EntryDetail(group: g, entry: entry).sheetStyle() }
  }
}

struct History: View {
  @Environment(Store.self) var store
  @State var search = ""
  @State var filter = 0
  @State var reverse = false
  @State var detail: Entry?
  @State var exportType: UTType?
  private func records(_ group: Group) -> [LedgerRecord] {
    var rows = group.records.filter { record in
      let e = record.entry
      if filter == 1 && (e.recipient != nil || e.kind == .income)
        || filter == 2 && e.recipient == nil
        || filter == 4 && e.kind != .income
        || filter == 3 && e.replaces == nil && record.replacedBySequence == nil
      {
        return false
      }
      if search.trimmed.isEmpty { return true }
      let fields =
        [
          e.title, e.author, e.payer, e.recipient ?? "", record.kind, group.money(e.amount),
          "#\(record.sequence)",
        ] + Array(e.shares.keys)
      return fields.joined(separator: " ").localizedCaseInsensitiveContains(search.trimmed)
    }
    if reverse { rows.reverse() }
    return rows
  }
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
                Text(g.name).font(.face(16, .semibold)).lineLimit(1)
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
            Menu {
              ExportOptions(type: $exportType)
            } label: {
              Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).charcoalButton()
            }.accessibilityLabel("Export history")
          }
          TextField("Find a bill or payer", text: $search).field()
          Picker("Entry type", selection: $filter) {
            Text("All").tag(0)
            Text("Bills").tag(1)
            Text("Income").tag(4)
            Text("Transfers").tag(2)
            Text("Edits").tag(3)
          }.pickerStyle(.segmented)
          Button {
            reverse.toggle()
          } label: {
            HStack {
              Text(reverse ? "Most recent first" : "Order added")
              Spacer()
              Image(systemName: reverse ? "arrow.up" : "arrow.down")
            }.font(.face(13, .semibold)).foregroundStyle(Style.blue).frame(minHeight: 44)
              .contentShape(Rectangle())
          }.buttonStyle(Press()).accessibilityIdentifier("reverseHistory")
          let events = records(g)
          LazyVStack(alignment: .leading, spacing: 14) {
            if events.isEmpty {
              ContentUnavailableView(
                g.entries.isEmpty ? "No entries yet" : "No matches",
                systemImage: "clock.arrow.circlepath")
            }
            ForEach(events) { record in
              let e = record.entry
              Button {
                detail = e
              } label: {
                VStack(alignment: .leading, spacing: 6) {
                  HStack {
                    Text(
                      "#\(record.sequence)  ·  "
                        + e.when.formatted(date: .abbreviated, time: .omitted))
                    Spacer()
                    Text("By " + e.author + (e.agent ? " via agent" : "")).lineLimit(1)
                  }.font(.face(12, .semibold)).foregroundStyle(Style.muted).padding(.horizontal, 6)
                  EntryRow(g: g, e: e, old: record.replacedBySequence != nil)
                }
              }.buttonStyle(Press()).accessibilityIdentifier("event.\(record.sequence)")
            }
          }.id(g.id).padding(.bottom, 20)
            .sheet(item: $detail) { e in EntryDetail(group: g, entry: e).sheetStyle() }
        } else {
          ContentUnavailableView(
            "No groups yet", systemImage: "clock.arrow.circlepath",
            description: Text("Your expenses and payments will appear here."))
        }
      }.padding(.horizontal, 20)
    }.scrollDismissesKeyboard(.interactively).refreshable { await store.refresh() }
      .onChange(of: store.current?.id) { _, _ in
        reverse = false
        search = ""
        filter = 0
      }
      .exportHistory(store.current, type: $exportType)
      .sensoryFeedback(.selection, trigger: reverse)
      .sensoryFeedback(.selection, trigger: filter)
  }
}
