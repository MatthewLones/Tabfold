import SwiftUI

struct SheetTop: View {
  var title: String
  @Environment(\.dismiss) private var dismiss
  init(_ title: String) { self.title = title }
  var body: some View {
    HStack {
      Text(title).font(Style.heading(33)).tracking(-1).lineLimit(1).minimumScaleFactor(0.65)
      Spacer()
      Button {
        dismiss()
      } label: {
        Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).charcoalButton()
      }
      .buttonStyle(Press()).accessibilityLabel("Close")
    }.padding(.top, 12)
  }
}
extension View {
  func field() -> some View {
    padding(.horizontal, 17).frame(minHeight: 54)
      .background(Style.sheet, in: RoundedRectangle(cornerRadius: 18))
  }
  func panel() -> some View { padding(20).frame(maxWidth: 520).frame(maxWidth: .infinity) }
}

struct NewGroup: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State var name = ""
  @State var me = ""
  @State var others = ""
  @State var currency = Group.defaultCurrency
  @State var icon = Group.icons[0]
  @State var error = ""
  var people: [String] {
    [me.trimmed] + others.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 15) {
        SheetTop("New group")
        HStack {
          IconPicker(icon: $icon)
          TextField("Group name", text: $name).field()
        }.sensoryFeedback(.selection, trigger: icon)
        TextField("Your name", text: $me).field()
        TextField("Friends, separated by commas", text: $others, axis: .vertical).field()
          .accessibilityIdentifier("friends")
        Text("Use a different name for each person. You can choose who shares each bill.").font(
          .footnote
        ).foregroundStyle(.secondary)
        HStack {
          Text("Currency")
          Spacer()
          Picker("Currency", selection: $currency) {
            ForEach(Group.locales.keys.sorted(), id: \.self) { Text($0) }
          }
        }.field()
        if !error.isEmpty { Text(error).foregroundStyle(.orange) }
        Action("Create group", "person.2.fill") {
          guard people.count >= 2, people.count <= 50, people.allSatisfy({ $0.count <= 40 }),
            Set(people.map { $0.lowercased() }).count == people.count
          else {
            error = "Use 2–50 distinct names, each up to 40 characters."
            return
          }
          let g = Group(
            name: name.trimmed, currency: currency, people: people, me: me.trimmed, icon: icon)
          do {
            try store.update(g)
            store.choose(g)
            dismiss()
          } catch { self.error = error.localizedDescription }
        }.disabled(
          name.trimmed.isEmpty || name.trimmed.count > 60 || me.trimmed.isEmpty || people.count < 2)
      }.panel()
    }.scrollDismissesKeyboard(.interactively)
  }
}

struct EntryDetail: View {
  let group: Group
  let entry: Entry
  @Environment(\.dismiss) var dismiss
  @State var editing = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        let record = group.records.first { $0.id == entry.id }
        SheetTop(record.map { "\($0.kind) #\($0.sequence)" } ?? "Details")
        EntryRow(g: group, e: entry)
        Text("Recorded by " + entry.author + (entry.agent ? " via agent" : "")).foregroundStyle(
          .secondary)
        VStack(alignment: .leading, spacing: 8) {
          Text("Dated " + entry.when.formatted(date: .long, time: .omitted))
          if let at = entry.recordedAt {
            Text(
              "Added "
                + Date(timeIntervalSince1970: at).formatted(date: .abbreviated, time: .standard))
          }
          if let to = entry.recipient { Text(entry.payer + " → " + to) }
          if let prior = record?.replacesSequence { Text("Corrects #\(prior)") }
          if let next = record?.replacedBySequence { Text("Corrected by #\(next)") }
        }.font(.face(14))
        if let code = entry.originalCurrency, let cents = entry.originalAmount {
          Text(
            "Original amount " + (Decimal(cents) / 100).formatted(.currency(code: code)) + " "
              + code)
        }
        let receipt = Album.folder(group.id).appending(path: entry.id + ".jpg")
        if FileManager.default.fileExists(atPath: receipt.path) {
          LocalPhoto(url: receipt, thumbnail: false).frame(maxHeight: 360).clipShape(
            RoundedRectangle(cornerRadius: 18))
        }
        if !entry.shares.isEmpty { Text("Original split").font(.face(16, .bold)) }
        ForEach(group.people, id: \.self) { member in
          if let share = entry.shares[member] {
            HStack {
              Text(group.label(member))
              Spacer()
              Text(group.money(share))
            }
          }
        }
        if let record {
          let net = group.balances(after: record.sequence)
          DisclosureGroup("Balances after #\(record.sequence)") {
            ForEach(group.people, id: \.self) { person in
              HStack {
                Text(person)
                Spacer()
                Text(group.money(net[person, default: 0]))
              }.padding(.vertical, 5)
            }
          }.font(.face(14, .semibold)).plate()
        }
        if let id = entry.replaces, let original = group.entries.first(where: { $0.id == id }) {
          Text("Previous version").font(.headline)
          EntryRow(g: group, e: original, old: true)
        }
        if !group.active.contains(entry) {
          Text("Replaced by a correction").foregroundStyle(.secondary)
        } else if !group.archived && entry.recipient == nil {
          Action("Edit expense", "pencil", light: false) { editing = true }
        }
      }.panel()
    }.sheet(isPresented: $editing, onDismiss: { dismiss() }) {
      ExpenseForm(group: group, prior: entry)
    }
  }
}

struct Settlement: View {
  let group: Group
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State var payment: Entry?
  @State var error = ""
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        SheetTop("Settle up")
        Text(
          group.payments.isEmpty
            ? "Everyone is square."
            : "Record a payment after it happens. No money moves in Tabfold."
        )
        .foregroundStyle(.secondary)
        ForEach(group.payments) { p in
          Button {
            payment = p
          } label: {
            HStack {
              Text(p.payer + " → " + (p.recipient ?? ""))
              Spacer()
              Text(group.money(p.amount)).bold()
              Image(systemName: "chevron.right").font(.caption)
            }.padding(18).charcoalButton(radius: 20)
          }.buttonStyle(Press()).disabled(store.busy)
        }
        if !error.isEmpty { Text(error).foregroundStyle(.orange) }
      }.panel()
    }.alert(
      "Record payment?",
      isPresented: Binding(get: { payment != nil }, set: { if !$0 { payment = nil } }),
      presenting: payment
    ) { p in
      Button("Record payment") {
        var entry = p
        entry.id = UUID().uuidString
        Task {
          do {
            try await store.post(entry, to: group)
            dismiss()
          } catch { self.error = error.localizedDescription }
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: { p in
      Text("\(p.payer) paid \(p.recipient ?? "") \(group.money(p.amount)).")
    }
  }
}
