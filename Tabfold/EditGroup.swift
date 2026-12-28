import SwiftUI

struct EditGroup: View {
  let group: Group
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State var name: String
  @State var icon: String
  @State var extra = ""
  @State var error = ""
  init(group: Group) {
    self.group = group
    _name = State(initialValue: group.name)
    _icon = State(initialValue: group.symbol)
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        SheetTop("Edit group")
        HStack {
          IconPicker(icon: $icon)
          TextField("Group name", text: $name).field()
        }
        Text("People").font(.headline)
        Text(group.people.joined(separator: ", ")).foregroundStyle(.secondary)
        TextField("Add people, separated by commas", text: $extra).field()
        Text("New people won’t be added to past bills.").font(.footnote).foregroundStyle(.secondary)
        if !error.isEmpty { Text(error).foregroundStyle(.orange) }
        Action("Save changes", "checkmark") {
          var copy = store.groups.first { $0.id == group.id } ?? group
          copy.name = name.trimmed
          copy.icon = icon
          copy.people += extra.split(separator: ",").map { String($0).trimmed }.filter {
            !$0.isEmpty
          }
          guard Set(copy.people.map { $0.lowercased() }).count == copy.people.count,
            copy.people.count <= 50, copy.people.allSatisfy({ $0.count <= 40 })
          else {
            error = "Use up to 50 different names, each up to 40 characters."
            return
          }
          do {
            try store.update(copy)
            dismiss()
          } catch { self.error = error.localizedDescription }
        }.disabled(name.trimmed.isEmpty || name.trimmed.count > 60)
      }.panel()
    }.presentationDetents([.medium, .large])
  }
}
