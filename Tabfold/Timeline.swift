import SwiftUI

extension Group {
  var csv: String {
    let g = self
    let format: (String) -> String = { value in
      let unsafe = value.first.map { "=+-@\t\r".contains($0) } ?? false
      return "\"" + (unsafe ? "'" : "") + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    var rows = ["id,date,title,currency,cents,payer,recipient,replaces,author,agent,shares"]
    for e in g.entries {
      let shares = e.shares.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(
        separator: " | ")
      let fields = [
        e.id, e.when.ISO8601Format(), e.title, g.currency, String(e.amount), e.payer,
        e.recipient ?? "", e.replaces ?? "", e.author, String(e.agent), shares,
      ]
      rows.append(fields.map(format).joined(separator: ","))
    }
    return rows.joined(separator: "\r\n")
  }
}
