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
    print("Cent allocation, corrections, settlements and persistence passed.")
  }
}
