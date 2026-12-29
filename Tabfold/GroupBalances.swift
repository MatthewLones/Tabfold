import SwiftUI

struct GroupBalances: View {
  @Environment(Store.self) private var store
  let g: Group
  @Binding var settling: Bool
  @State private var sorted = false
  @State private var selected = ""
  @State private var showPerson = false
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
    let peak = max(1, net.values.map { abs($0) }.max() ?? 0)
    let payments = g.payments
    let mine = net[g.me] ?? 0
    let personal = payments.filter { $0.payer == g.me || $0.recipient == g.me }
    let canSettle = !g.archived && !payments.isEmpty
    let roster = sortedMembers(net)
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 14) {
          Button {
            settling = true
          } label: {
            VStack(alignment: .leading, spacing: 5) {
              Text("Your balance").font(.face(13, .medium)).foregroundStyle(Style.muted)
              Text(mine == 0 ? "You’re settled up" : "\(g.balanceLabel) \(g.money(abs(mine)))")
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .foregroundStyle(mine < 0 ? Style.debt : Style.mint)
                .lineLimit(1).minimumScaleFactor(0.52)
              if !personal.isEmpty {
                let names = personal.map { mine > 0 ? $0.payer : ($0.recipient ?? "") }
                Text((mine > 0 ? "From " : "To ") + names.joined(separator: ", "))
                  .font(.face(14)).foregroundStyle(Style.muted).lineLimit(2)
              }
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
          }.buttonStyle(Press()).disabled(!canSettle).accessibilityIdentifier("myReimbursements")
          if canSettle {
            Button {
              settling = true
            } label: {
              HStack {
                Text("View reimbursements").font(.face(15, .semibold))
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 16, weight: .semibold))
              }.foregroundStyle(Style.blue).padding(.horizontal, 14).frame(minHeight: 46)
                .background(Style.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
            }.buttonStyle(Press()).accessibilityIdentifier("reimbursements")
          }
        }.padding(18).background(Style.sheet, in: RoundedRectangle(cornerRadius: 20))
        HStack {
          Text("Everyone").font(.face(17, .semibold))
          Spacer()
          Button {
            sorted.toggle()
          } label: {
            Image(systemName: sorted ? "textformat.abc" : "arrow.up.arrow.down").foregroundStyle(
              Style.blue
            ).frame(width: 44, height: 44)
          }.accessibilityLabel(sorted ? "Sort by name" : "Sort by balance")
        }.padding(.top, 12)
        VStack(spacing: 0) {
          ForEach(roster, id: \.self) { p in
            if p != roster.first {
              Rectangle().fill(.white.opacity(0.09)).frame(height: 1).padding(.leading, 62)
            }
            Button {
              selected = p
              showPerson = true
            } label: {
              memberRow(p, value: net[p] ?? 0, peak: peak)
            }.buttonStyle(Press())
          }
        }.background(Style.sheet, in: RoundedRectangle(cornerRadius: 20))
      }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 16)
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
  private func memberRow(_ p: String, value: Int, peak: Int) -> some View {
    let tint = value > 0 ? Style.mint : value < 0 ? Style.debt : Style.muted
    return HStack(spacing: 10) {
      Text(p.split(separator: " ").prefix(2).map { String($0.prefix(1)) }.joined().uppercased())
        .font(.face(14, .bold)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
        .frame(width: 38, height: 38).background(tint.opacity(0.12), in: Circle())
        .accessibilityHidden(true)
      VStack(spacing: 8) {
        HStack(spacing: 6) {
          Text(p + (p == g.me ? " (me)" : "")).font(.face(16, .medium)).lineLimit(2)
          Spacer(minLength: 0)
          Text((value > 0 ? "+" : "") + g.money(value))
            .font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(tint)
            .lineLimit(1).minimumScaleFactor(0.62).layoutPriority(1)
        }
        LedgerBar(fraction: Double(abs(value)) / Double(peak), tint: tint)
      }
    }.padding(14).contentShape(Rectangle())
  }
}
