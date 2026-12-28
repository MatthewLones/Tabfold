import Foundation

/// Sequence comes from append order. A corrected or backdated bill never renumbers a row.
struct LedgerRecord: Identifiable, Encodable {
  let sequence: Int
  let entry: Entry
  let kind: String
  let replacesSequence: Int?
  let replacedBySequence: Int?
  var id: String { entry.id }
}

extension Group {
  var records: [LedgerRecord] {
    var positions = [String: Int]()
    var replacements = [String: Int]()
    for (index, entry) in entries.enumerated() {
      positions[entry.id] = index + 1
      if let prior = entry.replaces { replacements[prior] = index + 1 }
    }
    return entries.enumerated().map { index, entry in
      LedgerRecord(
        sequence: index + 1, entry: entry,
        kind: entry.replaces == nil ? entry.typeName : "Correction",
        replacesSequence: entry.replaces.flatMap { positions[$0] },
        replacedBySequence: replacements[entry.id])
    }
  }

  func balances(after sequence: Int) -> [String: Int] {
    var snapshot = self
    snapshot.entries = Array(entries.prefix(sequence))
    return snapshot.balances
  }

  func historyJSON() throws -> Data {
    struct Archive: Encodable {
      let version = 1
      let groupID, name, currency: String
      let people: [String]
      let records: [LedgerRecord]
      let amountUnit = "cents"
      let dateUnit = "Unix seconds"
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
    return try encoder.encode(
      Archive(groupID: id, name: name, currency: currency, people: people, records: records))
  }

  var csv: String {
    func quote(_ value: String) -> String {
      let start = value.trimmingCharacters(in: .whitespacesAndNewlines).first
      let unsafe =
        start.map { "=+-@".contains($0) } == true
        || value.first.map { "\t\r\n".contains($0) } == true
      return "\"" + (unsafe ? "'" : "") + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    let header =
      [
        "sequence", "type", "expense_date_utc", "recorded_at_utc", "title", "currency",
        "amount_cents", "payer", "recipient", "recorded_by", "agent", "replaces_sequence",
        "replaced_by_sequence", "entry_id", "replaces_id", "group_id", "group_name", "entry_type",
        "original_currency", "original_amount_cents", "icon",
      ] + people.map { "share_cents: " + $0 }
    var rows = [header.map(quote).joined(separator: ",")]
    for record in records {
      let e = record.entry
      let timestamp = e.recordedAt.map { Date(timeIntervalSince1970: $0).ISO8601Format() } ?? ""
      var fields = [
        String(record.sequence), record.kind, e.when.ISO8601Format(), timestamp, e.title,
        currency, String(e.amount), e.payer, e.recipient ?? "", e.author, String(e.agent),
      ]
      fields += [
        record.replacesSequence.map(String.init) ?? "",
        record.replacedBySequence.map(String.init) ?? "",
        e.id, e.replaces ?? "", id, name, e.typeName, e.originalCurrency ?? "",
        e.originalAmount.map(String.init) ?? "", e.icon ?? "",
      ]
      fields += people.map { e.shares[$0].map(String.init) ?? "" }
      rows.append(fields.map(quote).joined(separator: ","))
    }
    return rows.joined(separator: "\r\n") + "\r\n"
  }
}
