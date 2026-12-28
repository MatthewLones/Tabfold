import Foundation

@main enum LedgerTests {
  static func main() throws {
    precondition("2,50".cents == 250 && "9.07".cents == 907)
    for value in ["-1", "1.111", "1e3", "9,00.00", "", "∞"] {
      precondition(value.cents == nil)
    }
    var sample = Group.demo
    precondition(sample.currency == "CAD" && sample.symbol == "tram.fill")
    sample.currency = "EUR"
    let entries = sample.entries
    var other = sample
    other.sample = false
    other.migrateDemoCurrency()
    precondition(other.currency == "EUR")
    sample.migrateDemoCurrency()
    precondition(sample.currency == "CAD" && sample.entries == entries)
    precondition(sample.paid - sample.share == sample.mine)
    var g = Group(name: "Weekend", currency: "USD", people: ["S", "M", "R"], me: "S")
    for amount in 1...1001 {
      let shares = Entry.divide(amount, among: g.people)
      precondition(shares.values.reduce(0, +) == amount)
      precondition(shares.values.max()! - shares.values.min()! <= 1)
    }
    let e = Entry(
      title: "Hotel", amount: 1001, payer: "S", shares: Entry.divide(1001, among: g.people),
      author: "S")
    g.entries.append(e)
    precondition(g.mine == 667 && g.balances.values.reduce(0, +) == 0)
    var correction = Entry(
      title: "Hotel", amount: 1001, payer: "R", shares: ["S": 650, "M": 351], author: "M")
    correction.replaces = e.id
    g.entries.append(correction)
    precondition(g.mine == -650 && g.expenses.count == 1)
    for var payment in g.payments {
      payment.id = UUID().uuidString
      g.entries.append(payment)
    }
    let data = try JSONEncoder().encode(g)
    let saved = try JSONDecoder().decode(Group.self, from: data)
    precondition(saved.entries.count == 4 && saved.expenses.count == 1)
    precondition(saved.payments.isEmpty && saved.balances.values.allSatisfy { $0 == 0 })
    // A backdated correction cannot change the first bill or its historical balances.
    g.entries[1].date = 10
    g.entries[1].recordedAt = 1_700_000_001
    g.entries[1].title = "  =SUM(\"A\",2)"
    g.entries[1].agent = true
    g.server = "https://hidden.example"
    precondition(g.records.map(\.sequence) == [1, 2, 3, 4])
    precondition(
      g.records.map(\.kind) == ["Expense", "Correction", "Reimbursement", "Reimbursement"])
    precondition(g.records[0].replacedBySequence == 2 && g.records[1].replacesSequence == 1)
    precondition(g.balances(after: 1)["S"] == 667 && g.balances(after: 2)["S"] == -650)
    precondition(g.balances(after: 4) == g.balances)
    let bytes = try g.historyJSON()
    let archive = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
    let events = archive["records"] as! [[String: Any]]
    precondition(archive["server"] == nil && events.count == 4)
    let raw = try JSONSerialization.data(withJSONObject: events.map { $0["entry"]! })
    let restored = try JSONDecoder().decode([Entry].self, from: raw)
    precondition(restored == g.entries && restored[0].recordedAt == nil)
    let rows = g.csv.components(separatedBy: "\r\n")
    precondition(rows.count == 6 && rows[1].contains(e.id))
    precondition(rows[2].contains("\"'  =SUM(\"\"A\"\",2)\""))
    precondition(rows[2].hasSuffix("\"650\",\"351\",\"\""))
    precondition(rows[3].contains("Reimbursement") && !g.csv.contains("hidden.example"))
    var refund = Group(name: "Home", currency: "CAD", people: ["A", "B"], me: "A")
    refund.entries.append(
      Entry(
        title: "Refund", amount: 102, payer: "A", shares: ["A": 51, "B": 51], author: "A",
        kind: .income, icon: "gift.fill", originalCurrency: "USD", originalAmount: 75))
    precondition(refund.mine == -51 && refund.total == -102 && refund.share == -51)
    refund.entries.append(
      Entry(
        title: "Transfer", amount: 51, payer: "A", shares: [:], recipient: "B", author: "B",
        kind: .transfer))
    precondition(refund.payments.isEmpty && refund.total == -102)
    precondition(refund.records.map(\.kind) == ["Income", "Transfer"])
    precondition(refund.csv.contains("\"USD\",\"75\""))
    print(
      "Splits, corrections, settlements, income, transfers, persistence, replay, CSV and JSON passed."
    )
  }
}
