import Security
import SwiftUI

struct Problem: LocalizedError {
  var errorDescription: String?
  init(_ reason: String) { errorDescription = reason }
}

struct Connection {
  let address: String
  let token: String
  init(_ code: String) throws {
    let parts = code.trimmed.components(separatedBy: "#")
    guard parts.count == 2, !parts[1].isEmpty, let url = URL(string: parts[0]),
      let host = url.host, url.user == nil, url.password == nil, url.query == nil,
      url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1"].contains(host))
    else {
      throw Problem("Use the entire connection code from the host, including the server address.")
    }
    address = parts[0]
    token = parts[1]
  }

  static func query(_ id: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "app.tabfold.connections",
      kSecAttrAccount as String: id,
    ]
  }
  func save(_ id: String) throws {
    let q = Self.query(id)
    let data = [kSecValueData as String: Data(token.utf8)]
    var add = q.merging(data) { $1 }
    add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    let result = SecItemAdd(add as CFDictionary, nil)
    guard
      result == errSecSuccess
        || (result == errSecDuplicateItem
          && SecItemUpdate(q as CFDictionary, data as CFDictionary) == errSecSuccess)
    else { throw Problem("Couldn’t save the group key on this phone.") }
  }
  init(_ group: Group) throws {
    var q = Self.query(group.id)
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard let server = group.server,
      SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
      let bytes = result as? Data
    else { throw Problem("Ask the host for a new invitation.") }
    try self.init(server + "#" + String(decoding: bytes, as: UTF8.self))
  }
  struct Key: Codable { let token: String }
  func send<T: Decodable>(_ path: String, _ data: Data? = nil) async throws -> T {
    var req = URLRequest(
      url: URL(string: address)!.appendingPathComponent(path), timeoutInterval: 12)
    req.httpMethod = data == nil ? "GET" : "POST"
    req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = data
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let (bytes, response) = try await session.data(for: req)
    guard let status = response as? HTTPURLResponse, (200..<300).contains(status.statusCode) else {
      throw Problem(
        (try? JSONDecoder().decode([String: String].self, from: bytes)["detail"])
          ?? "Check the connection and entry details.")
    }
    let result = try JSONDecoder().decode(T.self, from: bytes)
    if let g = result as? Group { try g.validate() }
    return result
  }
}

@Observable @MainActor
final class Store {
  static let shared = Store()
  var groups = [Group]()
  var selected = ""
  var current: Group? {
    groups.first { $0.id == selected } ?? groups.first { !$0.archived } ?? groups.first
  }
  var welcomeDestination: Welcome.Destination?
  var page = Page.groups
  var path: [String] = []
  var busy = false
  var warning: String?
  var pulse = 0
  private var locked = false
  private let file: URL

  init() {
    #if DEBUG
      let testing = ProcessInfo.processInfo.arguments.contains("-uiTesting")
      file = URL.applicationSupportDirectory.appending(path: testing ? "test.json" : "ledger.json")
    #else
      let testing = false
      file = URL.applicationSupportDirectory.appending(path: "ledger.json")
    #endif
    do {
      try FileManager.default.createDirectory(
        at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
      if !testing && FileManager.default.fileExists(atPath: file.path) {
        groups = try JSONDecoder().decode([Group].self, from: Data(contentsOf: file))
        for g in groups { try g.validate() }
        var migrated = groups
        for i in migrated.indices { migrated[i].migrateDemoCurrency() }
        if migrated.map(\.currency) != groups.map(\.currency) { try persist(migrated) }
        selected = UserDefaults.standard.string(forKey: "selected") ?? ""
      } else {
        #if DEBUG
          if testing && !ProcessInfo.processInfo.arguments.contains("-emptyWelcome") {
            groups = [.demo]
            if ProcessInfo.processInfo.arguments.contains("-debtDemo") {
              groups[0].me = "Mia"
            }
            groups += [
              Group(
                name: "Lake House", currency: "CAD", people: ["Sam", "Alex"], me: "Sam",
                icon: "house.fill"),
              Group(
                name: "Weekend Away", currency: "CAD", people: ["Sam", "Mia"], me: "Sam",
                icon: "beach.umbrella.fill"),
            ]
          }
        #endif
      }
    } catch {
      groups.removeAll()
      locked = true
      warning = "Couldn’t open your ledger. The original file has been left untouched."
    }
  }
  func choose(_ g: Group, open: Bool = true) {
    selected = g.id
    if !ProcessInfo.processInfo.arguments.contains("-uiTesting") {
      UserDefaults.standard.set(selected, forKey: "selected")
    }
    if open { path = [g.id] }
  }
  func persist(_ next: [Group]) throws {
    guard !locked else { throw Problem("Ledger unavailable. Reopen the app.") }
    try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
    groups = next
  }
  func update(_ group: Group) throws {
    var next = groups
    if let index = next.firstIndex(where: { $0.id == group.id }) {
      let old = next[index]
      guard group.entries.starts(with: old.entries), group.people.starts(with: old.people),
        group.me == old.me, group.currency == old.currency
      else {
        throw Problem("Saved history has changed. Reopen this group before continuing.")
      }
      next[index] = group
    } else {
      next.append(group)
    }
    try persist(next)
  }
  func accept(_ link: Connection, expected: String? = nil) async throws {
    var g: Group = try await link.send("group")
    guard expected == nil || expected == g.id else { throw Problem("Group mismatch.") }
    if let prior = groups.first(where: { $0.id == g.id }) {
      guard prior.server == link.address || (prior.server == nil && expected == g.id),
        prior.me == g.me, g.entries.starts(with: prior.entries),
        g.currency == prior.currency, g.people.starts(with: prior.people)
      else { throw Problem("This group already has a different account.") }
    }
    g.server = link.address
    try link.save(g.id)
    try update(g)
    choose(g, open: expected == nil)
  }
  func share(_ g: Group, code: String) async throws {
    let admin = try Connection(code)
    let key: Connection.Key = try await admin.send("groups", JSONEncoder().encode(g))
    try await accept(Connection(admin.address + "#" + key.token), expected: g.id)
  }
  func refresh(_ group: Group? = nil) async {
    guard !busy, let g = group ?? current, let server = g.server else {
      if !locked { warning = nil }
      return
    }
    do {
      var fresh: Group = try await Connection(g).send("group")
      guard !busy, fresh.id == g.id, fresh.me == g.me,
        let old = groups.first(where: { $0.id == fresh.id }),
        fresh.entries.count >= old.entries.count
      else { return }
      fresh.server = server
      fresh.archived = old.archived
      if fresh.entries != old.entries || fresh.people != old.people { try update(fresh) }
      warning = nil
    } catch { if !Task.isCancelled { warning = "Offline · Showing saved history" } }
  }
  func addPerson(_ name: String, to group: Group) async throws {
    guard !busy, let prior = groups.first(where: { $0.id == group.id }),
      let server = prior.server, !prior.archived, prior.people.first == prior.me
    else { throw Problem("Only the group owner can add people.") }
    let person = name.trimmed
    guard !person.isEmpty, person.unicodeScalars.count <= 40, prior.people.count < 50,
      !prior.people.contains(where: { $0.caseInsensitiveCompare(person) == .orderedSame })
    else { throw Problem("Use a distinct name of up to 40 characters.") }
    busy = true
    defer { busy = false }
    let body = try JSONEncoder().encode(["person": person])
    var fresh: Group = try await Connection(prior).send("members", body)
    guard fresh.id == prior.id, fresh.me == prior.me, fresh.people.contains(person)
    else { throw Problem("Check the group and try again.") }
    fresh.server = server
    fresh.archived = prior.archived
    try update(fresh)
    warning = nil
    pulse += 1
  }
  func post(_ e: Entry, to group: Group) async throws {
    guard !busy, var g = groups.first(where: { $0.id == group.id }), !g.archived else {
      throw Problem("Reopen the group and try again.")
    }
    busy = true
    defer { busy = false }
    if let server = g.server {
      let link = try Connection(g)
      let result: Group = try await link.send("entries", JSONEncoder().encode(e))
      guard result.id == g.id, result.me == g.me else { throw Problem("Unexpected group.") }
      g = result
      g.server = server
    } else if !g.entries.contains(where: { $0.id == e.id }) {
      if let id = e.replaces, !g.active.contains(where: { $0.id == id }) {
        throw Problem("This entry has changed.")
      }
      var event = e
      event.recordedAt = Date.now.timeIntervalSince1970
      g.entries.append(event)
      try g.validate()
    }
    try update(g)
    pulse += 1
    warning = nil
  }
}

extension Group {
  func validate() throws {
    let members = Set(people)
    let invalid = Problem("This ledger contains invalid data.")
    guard UUID(uuidString: id) != nil, members.count == people.count,
      (1...50).contains(people.count),
      members.contains(me), Self.locales[currency] != nil, entries.count <= 100000
    else { throw invalid }
    var ids = Set<String>()
    var bills = Set<String>()
    for e in entries {
      guard UUID(uuidString: e.id) != nil, ids.insert(e.id).inserted, members.contains(e.payer),
        members.contains(e.author), (1...9_999_999_999).contains(e.amount),
        (0...253_402_300_799).contains(e.date), (0...253_402_300_799).contains(e.recordedAt ?? 0)
      else { throw invalid }
      guard (e.originalCurrency == nil) == (e.originalAmount == nil),
        (1...9_999_999_999).contains(e.originalAmount ?? 1),
        Self.locales[e.originalCurrency ?? currency] != nil,
        e.kind != .transfer || e.recipient != nil
      else { throw invalid }
      if let to = e.recipient {
        guard e.kind == nil || e.kind == .transfer else { throw invalid }
        guard members.contains(to), to != e.payer, e.shares.isEmpty, e.replaces == nil else {
          throw invalid
        }
      } else {
        guard Set(e.shares.keys).isSubset(of: members),
          e.shares.values.allSatisfy({ (0...e.amount).contains($0) }),
          e.shares.values.reduce(0, +) == e.amount
        else { throw invalid }
        if let old = e.replaces, bills.remove(old) == nil { throw invalid }
        bills.insert(e.id)
      }
    }
  }
}
