import SwiftUI

struct GroupBalances: View {
  @Environment(Store.self) private var store
  let g: Group
  @Binding var settling: Bool
  @State private var sorted = false
  @State private var selected = ""
  @State private var showPerson = false
  private var personalPayments: [Entry] {
    g.payments.filter { $0.payer == g.me || $0.recipient == g.me }
  }
  private var counterparties: String {
    let names: [String] = personalPayments.map { item in
      if g.mine > 0 { return item.payer }
      return item.recipient ?? ""
    }
    return (g.mine > 0 ? "From " : "To ") + names.joined(separator: ", ")
  }
  private var personSummary: String {
    let paid: Int = g.expenses.filter { $0.payer == selected }.reduce(0) { $0 + $1.amount }
    let cost: Int = g.expenses.reduce(0) { $0 + ($1.shares[selected] ?? 0) }
    return "Paid \(g.money(paid))  ·  Share \(g.money(cost))"
  }
  private func sortedMembers(_ net: [String: Int]) -> [String] {
    g.people.sorted { a, b in
      if sorted && net[a] != net[b] { return (net[a] ?? 0) > (net[b] ?? 0) }
      return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
    }
  }
  var body: some View {
    let net = g.balances
    let payments = personalPayments
    ScrollView {
      VStack(alignment: .leading, spacing: 9) {
        Button {
          settling = true
        } label: {
          HStack(spacing: 14) {
            Badge(g.mine == 0 ? "checkmark" : g.mine > 0 ? "arrow.down.left" : "arrow.up.right", 46)
            VStack(alignment: .leading, spacing: 4) {
              Text(g.mine == 0 ? "You’re settled up" : "\(g.balanceLabel) \(g.money(abs(g.mine)))")
                .font(.system(.headline, design: .rounded))
              if !payments.isEmpty {
                Text(counterparties)
                  .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
              }
            }
            Spacer()
            if !g.archived && !g.payments.isEmpty {
              Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
          }.plate()
        }.buttonStyle(Press()).disabled(g.archived || g.payments.isEmpty)
        HStack {
          Text("Balances").font(Style.heading(25))
          Spacer()
          Button {
            sorted.toggle()
          } label: {
            Image(systemName: sorted ? "textformat.abc" : "arrow.up.arrow.down").foregroundStyle(
              Style.mint
            ).frame(width: 44, height: 44)
          }.accessibilityLabel(sorted ? "Sort by name" : "Sort by balance")
        }.padding(.top, 8)
        let roster = sortedMembers(net)
        ForEach(roster, id: \.self) { p in
          let value = net[p] ?? 0
          Button {
            selected = p
            showPerson = true
          } label: {
            memberRow(p, value: value)
          }.buttonStyle(Press())
        }
      }.padding(.horizontal, 20).padding(.vertical, 10)
    }.refreshable { await store.refresh() }
      .sheet(isPresented: $showPerson) {
        ScrollView {
          VStack(alignment: .leading, spacing: 4) {
            SheetTop(selected)
            Text(personSummary)
              .font(.subheadline).foregroundStyle(.secondary)
            Timeline(g: g, person: selected)
          }.panel()
        }.sheetStyle()
      }
  }
  private func memberRow(_ p: String, value: Int) -> some View {
    HStack(spacing: 13) {
      Text(
        p.split(separator: " ").prefix(2).map { String($0.prefix(1)) }.joined().uppercased()
      )
      .font(.system(.subheadline, design: .rounded, weight: .semibold))
      .frame(width: 38, height: 38).background(.white.opacity(0.1), in: Circle())
      Text(p + (p == g.me ? " (you)" : "")).lineLimit(1)
      Spacer()
      Text((value > 0 ? "+" : "") + g.money(value)).font(
        .system(.headline, design: .rounded)
      )
      .foregroundStyle(
        value > 0
          ? Style.mint : value < 0 ? Color(red: 1, green: 0.48, blue: 0.43) : .secondary)
    }.padding(.leading, 11).padding(.trailing, 18).padding(.vertical, 9).background(
      Style.sheet, in: Capsule())
  }
}
