import Foundation

// Store.swift references a UI enum. The test only uses its Connection and validation code.
enum Page { case groups }

@main
enum AppleClient {
  static func main() async throws {
    let member = try Connection(readLine()!)
    var group: Group = try await member.send("group")
    precondition(group.me == "Ben" && group.currency == "CAD" && group.icon == "tent.fill")
    let encoder = JSONEncoder()
    switch CommandLine.arguments[1] {
    case "expense":
      precondition(group.entries.isEmpty)
      struct Grant: Encodable { let person: String; let agent: Bool }
      let key: Connection.Key = try await member.send(
        "keys", encoder.encode(Grant(person: group.me, agent: true)))
      let agent = try Connection(member.address + "#" + key.token)
      let expense = Entry(
        title: "Café, \"breakfast\"", amount: 1001, payer: group.me,
        shares: Entry.divide(1001, among: group.people), date: 1_700_000_001.75,
        author: group.me, kind: .expense, icon: "☕️", originalCurrency: "EUR", originalAmount: 675)
      let payload = try encoder.encode(expense)
      let saved: Group = try await agent.send("entries", payload)
      let retry: Group = try await agent.send("entries", payload)
      precondition(saved.entries.count == 1 && saved.entries == retry.entries)
      precondition(saved.entries[0].agent && saved.entries[0].recordedAt != nil)
      precondition(saved.balances == ["Ada": -334, "Ben": 667, "Céline": -333])
      // Captured by the harness to check for secrets in exports.
      print(key.token)
    case "income":
      precondition(group.entries.count == 2 && group.active.count == 1)
      precondition(group.records[0].replacedBySequence == 2 && group.records[1].replacesSequence == 1)
      precondition(group.entries[1].author == "Ada" && !group.entries[1].agent)
      precondition(group.balances(after: 1) == ["Ada": -334, "Ben": 667, "Céline": -333])
      precondition(group.balances == ["Ada": -335, "Ben": 669, "Céline": -334])
      let income = Entry(
        title: "=Refund", amount: 101, payer: "Ada", shares: Entry.divide(101, among: group.people),
        date: 1_699_000_000, author: group.me, kind: .income)
      group = try await member.send("entries", encoder.encode(income))
      precondition(group.total == 902 && group.mine == 703)
    case "settle":
      precondition(group.entries.count == 4 && group.payments.count == 1)
      var payment = group.payments[0]
      precondition(payment.payer == "Céline" && payment.recipient == "Ben" && payment.amount == 301)
      payment.id = UUID().uuidString
      group = try await member.send("entries", encoder.encode(payment))
      precondition(group.entries.count == 5 && group.balances.values.allSatisfy { $0 == 0 })
      group.server = member.address
      try group.historyJSON().write(to: URL(fileURLWithPath: "apple.json"))
      try Data(group.csv.utf8).write(to: URL(fileURLWithPath: "apple.csv"))
    default:
      throw Problem("Unknown test phase")
    }
  }
}
