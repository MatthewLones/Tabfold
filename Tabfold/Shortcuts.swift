import AppIntents
import Foundation

struct AddBill: AppIntent {
  static let title: LocalizedStringResource = "Add an expense"
  static var description = IntentDescription(
    "Split a bill you paid equally with everyone in an edensplit group.")
  static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

  @Parameter(title: "Group name") var groupName: String
  @Parameter(title: "Description") var bill: String
  @Parameter(title: "Amount", description: "In the group currency, e.g. 12.50") var amount: String

  @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
    let store = Store.shared
    let groups = store.groups.filter {
      !$0.archived && $0.name.localizedCaseInsensitiveCompare(groupName.trimmed) == .orderedSame
    }
    guard let g = groups.first, groups.count == 1 else {
      throw Problem("Use a unique active group name.")
    }
    guard let cents = amount.cents, cents > 0, !bill.trimmed.isEmpty, bill.trimmed.count <= 100
    else {
      throw Problem("Enter a description and a positive amount with up to two decimals.")
    }
    try await requestConfirmation(
      dialog:
        "Split \(g.money(cents)) \(g.currency) for \(bill) between all \(g.people.count) members of \(g.name), paid by \(g.me)?"
    )
    let e = Entry(
      title: bill.trimmed, amount: cents, payer: g.me, shares: Entry.divide(cents, among: g.people),
      author: g.me, agent: true)
    try await store.post(e, to: g)
    return .result(dialog: "Added \(bill) to \(g.name).")
  }
}

struct TabfoldShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: AddBill(),
      phrases: ["Add an expense in \(.applicationName)", "Split a bill with \(.applicationName)"],
      shortTitle: "Add an expense", systemImageName: "receipt")
  }
}
