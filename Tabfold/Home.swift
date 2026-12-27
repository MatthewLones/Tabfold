import SwiftUI

struct Paper: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let n = 29
    path.move(to: .zero)
    for edge in [0, 1] {
      let y = edge == 0 ? 0 : rect.height
      let step = rect.width / CGFloat(n) * (edge == 0 ? 1 : -1)
      let x = edge == 0 ? 0 : rect.width
      path.addLine(to: CGPoint(x: x, y: y))
      for i in 0..<n {
        path.addLine(to: CGPoint(x: x + step * (CGFloat(i) + 0.5), y: y + step * 0.42))
        path.addLine(to: CGPoint(x: x + step * CGFloat(i + 1), y: y))
      }
    }
    path.closeSubpath()
    return path
  }
}

struct Receipt: View {
  let g: Group
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var tilt = false
  @AppStorage("haptics") private var haptics = true
  var body: some View {
    VStack(spacing: 10) {
      HStack {
        Text(g.mine == 0 ? "ALL SETTLED" : g.mine > 0 ? "YOU’RE OWED" : "YOU OWE").tracking(1.4)
        Spacer()
        Text(g.currency).tracking(1)
      }.font(.system(.caption, design: .monospaced, weight: .bold))
      Text(g.money(abs(g.mine))).font(.system(size: 59, weight: .semibold, design: .rounded))
        .tracking(-2.5).frame(maxWidth: .infinity, alignment: .leading).lineLimit(1)
        .minimumScaleFactor(0.43)
        .contentTransition(.numericText()).animation(reduced ? nil : .snappy, value: g.mine)
      Canvas { context, size in
        var line = Path()
        line.move(to: .zero)
        line.addLine(to: CGPoint(x: size.width, y: 0))
        context.stroke(
          line, with: .color(.black.opacity(0.36)), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
      }.frame(height: 1).padding(.vertical, 4)
      total("You paid", g.expenses.filter { $0.payer == g.me }.reduce(0) { $0 + $1.amount })
      total("Your share", g.expenses.reduce(0) { $0 + ($1.shares[g.me] ?? 0) })
      HStack {
        Text("\(g.expenses.count) " + (g.expenses.count == 1 ? "EXPENSE" : "EXPENSES"))
          .font(.system(.caption2, design: .monospaced, weight: .medium)).tracking(1)
        Spacer()
        HStack(spacing: 2) {
          ForEach(0..<23, id: \.self) { i in
            Rectangle().frame(width: [2, 1, 3, 1, 1, 2, 4][i % 7], height: 18)
          }
        }
      }.opacity(0.72).padding(.top, 7)
    }
    .padding(.horizontal, 24).padding(.vertical, 27).foregroundStyle(Style.ink)
    .background(
      Paper().fill(
        LinearGradient(
          colors: [
            Color(red: 1, green: 0.99, blue: 0.945),
            Color(red: 0.92, green: 0.91, blue: 0.86),
          ], startPoint: .topLeading, endPoint: .bottomTrailing)
      )
      .shadow(color: .black.opacity(0.3), radius: 6, y: 4)
    )
    .rotationEffect(.degrees(tilt && !reduced ? 0 : -2))
    .background(
      Paper().fill(Style.mint.gradient).rotationEffect(.degrees(tilt && !reduced ? -3 : 5)).offset(
        x: 6, y: 4)
    )
    .shadow(color: .black.opacity(0.22), radius: 10, y: 9)
    .frame(maxWidth: 344).padding(.horizontal, 24).padding(.vertical, 22)
    .onTapGesture { tilt.toggle() }.accessibilityHint("Tap to rotate the receipt")
    .animation(reduced ? nil : .spring(response: 0.32, dampingFraction: 0.71), value: tilt)
    .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.58), trigger: tilt) { _, _ in haptics
    }
  }
  func total(_ name: String, _ amount: Int) -> some View {
    HStack {
      Text(name)
      Spacer()
      Text(g.money(amount)).bold()
    }.font(.system(.subheadline, design: .monospaced))
  }
}

struct EntryRow: View {
  let g: Group
  let e: Entry
  var old = false
  var symbol: String {
    if e.recipient != nil { return "arrow.left.arrow.right" }
    let text = e.title.lowercased()
    for (word, symbol) in [
      ("coffee", "cup.and.saucer.fill"), ("taxi", "car.fill"), ("grocer", "basket.fill"),
      ("apart", "bed.double.fill"), ("hotel", "bed.double.fill"), ("dinner", "fork.knife"),
      ("lunch", "fork.knife"),
    ] where text.contains(word) { return symbol }
    return "receipt"
  }
  var body: some View {
    HStack(spacing: 13) {
      RowIcon(symbol).foregroundStyle(e.recipient == nil ? .white : Style.mint)
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 4) {
          Text(e.title).strikethrough(old)
          if e.agent {
            Image(systemName: "sparkles").foregroundStyle(Style.mint).accessibilityLabel("Agent")
          }
        }.font(.headline).lineLimit(1)
        Text(
          g.label(e.payer) + (e.recipient.map { " → " + g.label($0) } ?? " paid") + " · "
            + e.when.formatted(.dateTime.month(.abbreviated).day())
        )
        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer(minLength: 0)
      Text(g.money(e.amount)).font(.system(.body, design: .rounded, weight: .semibold)).lineLimit(1)
        .minimumScaleFactor(0.6)
    }.padding(.vertical, 7).opacity(old ? 0.55 : 1).contentShape(Rectangle())
  }
}

struct Home: View {
  @Environment(Store.self) var store
  @State private var expense = false
  @State private var settle = false
  @State private var detail: Entry?
  @State private var connect = false
  @State private var create = false
  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        if let g = store.current {
          HStack {
            Button {
              store.page = .groups
            } label: {
              HStack(spacing: 8) {
                Text(g.name).font(Style.heading()).tracking(-1.5).minimumScaleFactor(0.55)
                  .lineLimit(1)
                Image(systemName: "chevron.down").font(.subheadline.bold()).foregroundStyle(
                  .secondary)
              }
            }.buttonStyle(Press()).accessibilityIdentifier("currentGroup")
            Spacer()
            Button {
              connect = true
            } label: {
              HStack(spacing: 7) {
                Image(systemName: "person.2.fill")
                Text("\(g.people.count)")
              }.font(.subheadline.bold()).padding(.horizontal, 16).frame(height: 43)
                .charcoalButton()
            }.buttonStyle(Press()).accessibilityLabel("Members and agents")
          }.padding(.top, 14)
          HStack {
            Text(g.sample ? "Sample group" : g.server == nil ? "On this iPhone" : "Shared group")
            Text("·")
            Text(g.money(g.expenses.reduce(0) { $0 + $1.amount }) + " total")
            Spacer()
          }.font(.subheadline).foregroundStyle(.secondary).padding(.top, 2)
          Receipt(g: g).id(g.id).padding(.vertical, 8)
          if !g.archived {
            HStack(spacing: 10) {
              Action("Settle up", "arrow.left.arrow.right", light: false) { settle = true }
              Action("Add expense", "plus") { expense = true }.accessibilityIdentifier("addExpense")
            }.lineLimit(1).minimumScaleFactor(0.72)
          } else {
            Text("Archived · Restore from Groups to add expenses").font(.subheadline)
          }
          HStack {
            Text("Recent").font(Style.heading(28)).tracking(-0.8)
            Spacer()
            Button("See all") { store.page = .history }.font(.subheadline.weight(.medium))
              .foregroundStyle(Style.mint)
          }.padding(.top, 26).padding(.bottom, 9)
          if g.entries.isEmpty {
            Text("Your first expense will appear here.").foregroundStyle(.secondary).padding()
          }
          ForEach(g.active.reversed().prefix(3)) { e in
            Button {
              detail = e
            } label: {
              EntryRow(g: g, e: e)
            }.buttonStyle(Press())
          }
          Color.clear.frame(height: 10)
            .sheet(isPresented: $expense) { ExpenseForm(group: g).sheetStyle() }
            .sheet(isPresented: $settle) { Settlement(group: g).sheetStyle() }
            .sheet(item: $detail) { e in EntryDetail(group: g, entry: e).sheetStyle() }
            .sheet(isPresented: $connect) { Connections(group: g).sheetStyle() }
        } else {
          Heading("Tabfold")
          Receipt(g: Group(name: "", currency: "USD", people: [], me: ""))
          Text("Split the first bill.").font(Style.heading(29)).padding(.top, 25)
          Text("Start a group for a trip, a home or a night out.").foregroundStyle(.secondary)
            .multilineTextAlignment(.center).padding(.vertical)
          Action("New group", "plus") { create = true }
          Button("Join a group") { store.page = .groups }.padding()
        }
      }.padding(.horizontal, 20)
    }.scrollIndicators(.hidden).refreshable { await store.refresh() }
      .sheet(isPresented: $create) { NewGroup().sheetStyle() }
  }
}
