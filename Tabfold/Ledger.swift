import Foundation

extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var cents: Int? {
    let text = trimmed.replacingOccurrences(of: ",", with: ".")
    guard text.range(of: #"^[0-9]{1,8}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
      let amount = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    else { return nil }
    return NSDecimalNumber(decimal: amount * 100).intValue
  }
}

struct Entry: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var title: String
  var amount: Int
  var payer: String
  var shares: [String: Int]
  var recipient: String?
  var replaces: String?
  var date = Date().timeIntervalSince1970
  var author: String
  var agent = false
  var recordedAt: Double?
  enum Kind: String, Codable, CaseIterable {
    case expense = "Expense"
    case income = "Income"
    case transfer = "Transfer"
  }
  var kind: Kind?
  var icon: String?
  var originalCurrency: String?
  var originalAmount: Int?
  var sign: Int { kind == .income ? -1 : 1 }
  var typeName: String { kind?.rawValue ?? (recipient == nil ? "Expense" : "Reimbursement") }
  var when: Date { Date(timeIntervalSince1970: date) }

  static func divide(_ cents: Int, among people: [String]) -> [String: Int] {
    guard !people.isEmpty else { return [:] }
    return Dictionary(
      uniqueKeysWithValues: people.enumerated().map {
        ($1, cents / people.count + ($0 < cents % people.count ? 1 : 0))
      })
  }
}

struct Group: Codable, Identifiable {
  var id = UUID().uuidString
  var name: String
  var currency: String
  var people: [String]
  var me: String
  var entries: [Entry] = []
  var server: String?
  var archived = false
  var sample = false
  var icon: String?
  static let defaultCurrency = "CAD"
  static let icons = [
    "house.fill", "beach.umbrella.fill", "tram.fill", "wineglass.fill", "airplane", "tent.fill",
    "snowflake", "cart.fill", "mountain.2.fill", "birthday.cake.fill", "sun.max.fill", "flame.fill",
    "gift.fill", "car.fill", "fork.knife", "soccerball", "guitars.fill", "sailboat.fill",
    "leaf.fill", "map.fill", "water.waves", "bicycle", "backpack.fill", "heart.fill", "star.fill",
  ]
  var symbol: String {
    if let icon, Self.icons.contains(icon) { return icon }
    return sample ? "tram.fill" : "house.fill"
  }
  var total: Int { expenses.reduce(0) { $0 + $1.sign * $1.amount } }
  var paid: Int { expenses.filter { $0.payer == me }.reduce(0) { $0 + $1.sign * $1.amount } }
  var share: Int { expenses.reduce(0) { $0 + $1.sign * ($1.shares[me] ?? 0) } }
  var balanceLabel: String { mine == 0 ? "Settled up" : mine > 0 ? "You’re owed" : "You owe" }
  mutating func migrateDemoCurrency() {
    if sample && server == nil && currency == "EUR" && name == "Lisbon" {
      currency = Self.defaultCurrency
    }
  }
  var active: [Entry] {
    let replaced = Set(entries.compactMap(\.replaces))
    return entries.filter { !replaced.contains($0.id) }
  }
  var expenses: [Entry] { active.filter { $0.recipient == nil } }
  var balances: [String: Int] {
    var net = Dictionary(uniqueKeysWithValues: people.map { ($0, 0) })
    for e in active {
      net[e.payer, default: 0] += e.sign * e.amount
      for (member, cost) in e.shares { net[member, default: 0] -= e.sign * cost }
      if let person = e.recipient { net[person, default: 0] -= e.amount }
    }
    return net
  }
  var mine: Int { balances[me] ?? 0 }
  var payments: [Entry] {
    var net = balances
    var result = [Entry]()
    for from in people {
      for to in people where net[from]! < 0 && net[to]! > 0 {
        let amount = min(-net[from]!, net[to]!)
        result.append(
          Entry(
            id: "\(from.utf8.count):\(from)\(to)", title: "Settlement",
            amount: amount, payer: from, shares: [:], recipient: to, author: me))
        net[from]! += amount
        net[to]! -= amount
      }
    }
    return result
  }
  func money(_ amount: Int) -> String {
    let value = Decimal(amount) / 100
    return value.formatted(
      .currency(code: currency).locale(Locale(identifier: Self.locales[currency] ?? "en_US")))
  }
  static let locales = [
    "USD": "en_US", "CAD": "en_CA", "GBP": "en_GB", "EUR": "en_IE", "AUD": "en_AU", "NZD": "en_NZ",
    "INR": "en_IN",
  ]
  func label(_ person: String) -> String { person == me ? "You" : person }
  static var demo: Group {
    let names = ["Sam", "Alex", "Mia", "Theo"]
    var g = Group(name: "Lisbon", currency: defaultCurrency, people: names, me: "Sam", sample: true)
    for (i, item) in [
      ("Apartment", 24000, 0), ("Airport taxi", 3800, 2), ("Groceries", 6640, 1),
      ("Dinner by the river", 11200, 3), ("Coffee & pastries", 2880, 0),
    ].enumerated() {
      g.entries.append(
        Entry(
          title: item.0, amount: item.1, payer: names[item.2],
          shares: Entry.divide(item.1, among: names),
          date: Date().timeIntervalSince1970 - Double(4 - i) * 82000, author: names[item.2]))
    }
    return g
  }
}
