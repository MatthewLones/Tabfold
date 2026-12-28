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
    let paid: Int = g.expenses.filter { $0.payer == selected }.reduce(0) {
      $0 + $1.sign * $1.amount
    }
    let cost: Int = g.expenses.reduce(0) { $0 + $1.sign * ($1.shares[selected] ?? 0) }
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
      VStack(alignment: .leading, spacing: 6) {
        Button {
          settling = true
        } label: {
          HStack(spacing: 14) {
            Badge(g.mine == 0 ? "paid" : "transfer", 50)
            VStack(alignment: .leading, spacing: 4) {
              Text(g.mine == 0 ? "You’re settled up" : "\(g.balanceLabel) \(g.money(abs(g.mine)))")
                .font(.body.weight(.semibold))
              if !payments.isEmpty {
                Text(counterparties)
                  .font(.face(13)).foregroundStyle(Style.muted).lineLimit(2)
              }
            }
            Spacer()
            if !g.archived && !g.payments.isEmpty {
              Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
          }.padding(.horizontal, 19).frame(minHeight: 73).background(
            Style.sheet, in: RoundedRectangle(cornerRadius: 26))
        }.buttonStyle(Press()).disabled(g.archived || g.payments.isEmpty).accessibilityIdentifier(
          "myReimbursements")
        if !g.archived && !g.payments.isEmpty {
          Button {
            settling = true
          } label: {
            Text("View reimbursements").font(.footnote.bold()).foregroundStyle(Style.blue)
              .frame(maxWidth: .infinity, minHeight: 48).background(Style.sheet, in: Capsule())
          }.buttonStyle(Press()).accessibilityIdentifier("reimbursements")
        }
        HStack {
          Text("Balances").font(.system(.body, design: .rounded, weight: .semibold))
          Spacer()
          Button {
            sorted.toggle()
          } label: {
            Image(systemName: sorted ? "textformat.abc" : "arrow.up.arrow.down").foregroundStyle(
              Style.blue
            ).frame(width: 36, height: 36)
          }.accessibilityLabel(sorted ? "Sort by name" : "Sort by balance")
        }.padding(.top, 20)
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
      }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 10)
    }.refreshable { await store.refresh() }
      .sheet(isPresented: $showPerson) {
        ScrollView {
          VStack(alignment: .leading, spacing: 4) {
            SheetTop(selected)
            Text(personSummary)
              .font(.face(13)).foregroundStyle(Style.muted)
            Timeline(g: g, person: selected)
          }.panel()
        }.sheetStyle()
      }
  }
  private func memberRow(_ p: String, value: Int) -> some View {
    HStack(spacing: 8) {
      Text(
        p.split(separator: " ").prefix(2).map { String($0.prefix(1)) }.joined().uppercased()
      )
      .font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(Color(white: 0.74))
      .frame(width: 40, height: 40).background(.white.opacity(0.22), in: Circle())
      Text(p + (p == g.me ? " (me)" : "")).font(.body).lineLimit(1)
      Spacer()
      Text((value > 0 ? "+" : "") + g.money(value)).font(
        .system(.body, design: .rounded, weight: .bold)
      )
      .foregroundStyle(
        value > 0
          ? Style.mint : value < 0 ? Style.debt : Color(white: 0.72))
    }.padding(.leading, 15).padding(.trailing, 18).padding(.vertical, 6).background(
      Style.sheet, in: Capsule())
  }
}
