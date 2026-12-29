import PhotosUI
import SwiftUI

private let formPanel = Color(red: 30 / 255.0, green: 40 / 255.0, blue: 60 / 255.0)

struct ExpenseForm: View {
  let group: Group
  let prior: Entry?
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var price = ""
  @State private var currency: String
  @State private var converted = ""
  @State private var kind: Entry.Kind
  @State private var payer: String
  @State private var recipient: String
  @State private var included: Set<String>
  @State private var custom = false
  @State private var amounts = [String: String]()
  @State private var date = Date()
  @State private var error = ""
  @State private var id = UUID().uuidString
  @State private var icon: String?
  @State private var icons = false
  @State private var calendar = false
  @State private var source = false
  @State private var camera = false
  @State private var library = false
  @State private var selected: PhotosPickerItem?
  @State private var receipt: Data?
  @State private var saving = false
  @State private var importing = false
  private let heading = Font.face(16, .semibold)
  private let muted = Style.muted

  init(group: Group, prior: Entry? = nil) {
    self.group = group
    self.prior = prior
    _kind = State(initialValue: prior?.kind ?? .expense)
    _payer = State(initialValue: prior?.payer ?? group.me)
    _recipient = State(initialValue: group.people.first { $0 != (prior?.payer ?? group.me) } ?? "")
    _currency = State(initialValue: prior?.originalCurrency ?? group.currency)
    _included = State(initialValue: Set(prior?.shares.keys.map { $0 } ?? group.people))
    if let e = prior {
      _name = State(initialValue: e.title)
      _icon = State(initialValue: e.icon)
      _price = State(
        initialValue: String(format: "%.2f", Double(e.originalAmount ?? e.amount) / 100))
      if e.originalAmount != nil {
        _converted = State(initialValue: String(format: "%.2f", Double(e.amount) / 100))
      }
      _date = State(initialValue: e.when)
      _custom = State(
        initialValue: e.shares
          != Entry.divide(e.amount, among: group.people.filter { e.shares[$0] != nil }))
      _amounts = State(
        initialValue: e.shares.mapValues { String(format: "%.2f", Double($0) / 100) })
    }
  }
  private var foreign: Bool { currency != group.currency }
  private var total: Int { (foreign ? converted : price).cents ?? 0 }
  private var members: [String] { group.people.filter(included.contains) }
  private var shares: [String: Int] {
    if kind == .transfer { return [:] }
    if !custom { return Entry.divide(total, among: members) }
    return Dictionary(uniqueKeysWithValues: members.map { ($0, amounts[$0]?.cents ?? -1) })
  }
  private var valid: Bool {
    guard total > 0, (price.cents ?? 0) > 0, name.trimmed.count <= 100 else { return false }
    if kind == .transfer { return payer != recipient && group.people.contains(recipient) }
    return !name.trimmed.isEmpty && !members.isEmpty && shares.values.allSatisfy { $0 >= 0 }
      && shares.values.reduce(0, +) == total
  }
  private var title: String { (prior == nil ? "Add " : "Edit ") + kind.rawValue.lowercased() }
  private var saveTitle: String {
    prior == nil ? "Save " + kind.rawValue.lowercased() : "Save correction"
  }
  private var chevron: some View {
    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
      .foregroundStyle(Style.blue)
  }
  private var entryTypes: some View {
    HStack(spacing: 4) {
      ForEach(Entry.Kind.allCases.filter {
        $0 != .transfer || (prior == nil && group.people.count > 1)
      }, id: \.self) { type in
        Button {
          kind = type
        } label: {
          Text(type.rawValue).font(.face(14, .semibold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(type == kind ? Color.white : muted)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(type == kind ? Style.field : Color.clear, in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }.buttonStyle(Press()).accessibilityAddTraits(type == kind ? .isSelected : [])
      }
    }.padding(4).background(Style.ink, in: RoundedRectangle(cornerRadius: 17))
  }
  private var header: some View {
    ZStack {
      Text(title).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 48).accessibilityAddTraits(.isHeader)
      HStack {
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark").font(.system(size: 21)).frame(width: 44, height: 44)
            .charcoalButton(prominent: true)
        }.accessibilityLabel("Close")
        Spacer()
      }
    }.padding(.top, 20).padding(.bottom, 14)
  }
  var body: some View {
    VStack(spacing: 0) {
      header.padding(.horizontal, 20)
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          entryTypes
          amountFields
          titleFields
          HStack(spacing: 10) {
            personField(
              kind == .income ? "Received by" : kind == .transfer ? "From" : "Paid by",
              selection: $payer, choices: group.people)
            dateField
          }
          if kind == .transfer {
            personField("To", selection: $recipient, choices: group.people.filter { $0 != payer })
          } else {
            split
          }
          if !error.isEmpty { Text(error).foregroundStyle(Style.debt) }
        }.padding(.horizontal, 20).padding(.bottom, 16)
      }.scrollDismissesKeyboard(.interactively)
    }.font(.body).foregroundStyle(.white)
      .safeAreaInset(edge: .bottom, spacing: 0) {
        saveButton.padding(.horizontal, 20).padding(.vertical, 8).background(Style.sheet)
      }
      .sensoryFeedback(.selection, trigger: kind)
      .sensoryFeedback(.selection, trigger: included)
      .onChange(of: payer) { _, value in
        if recipient == value { recipient = group.people.first { $0 != value } ?? "" }
      }
      .onChange(of: currency) { _, _ in converted = "" }
      .sheet(isPresented: $icons) { iconPicker }
      .sheet(isPresented: $calendar) {
        DatePicker(
          "When", selection: $date, in: Date(timeIntervalSince1970: 0)...max(Date(), date),
          displayedComponents: .date
        )
        .datePickerStyle(.graphical).tint(Style.blue).padding()
        .onChange(of: date) { _, _ in calendar = false }.presentationDetents([.medium, .large])
      }
      .confirmationDialog("Receipt", isPresented: $source) {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
          Button("Take photo") { camera = true }
        }
        Button("Choose photo") { library = true }
        if receipt != nil { Button("Remove photo", role: .destructive) { receipt = nil } }
      }
      .fullScreenCover(isPresented: $camera) {
        ReceiptCamera { data in
          if let data { receipt = data }
          camera = false
        }.ignoresSafeArea()
      }
      .photosPicker(isPresented: $library, selection: $selected, matching: .images)
      .onChange(of: selected) { _, item in
        guard let item else { return }
        importing = true
        Task {
          defer {
            selected = nil
            importing = false
          }
          do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
              throw Problem("Photo unavailable.")
            }
            receipt = data
          } catch { self.error = error.localizedDescription }
        }
      }
      .disabled(saving).interactiveDismissDisabled(saving)
      .presentationCornerRadius(40).presentationBackground(Style.sheet)
      .presentationDragIndicator(.hidden).preferredColorScheme(.dark)
  }
  private var titleFields: some View {
    HStack(spacing: 6) {
      Button {
        icons = true
      } label: {
        ZStack {
          if let icon {
            Badge(icon, 25)
          } else {
            Image(systemName: "face.smiling").font(.system(size: 20)).foregroundStyle(Style.blue)
          }
        }.frame(width: 44, height: 48).contentShape(Rectangle())
      }.accessibilityLabel("Choose icon")
      TextField(kind == .transfer ? "Transfer" : "E.g. Drinks", text: $name)
        .accessibilityLabel("Title").accessibilityIdentifier("description")
      Button {
        source = true
      } label: {
        Image(systemName: receipt == nil ? "camera" : "checkmark.circle.fill")
          .font(.system(size: 19)).foregroundStyle(receipt == nil ? Style.blue : Style.mint)
          .frame(width: 44, height: 48).contentShape(Rectangle())
      }.accessibilityLabel("Receipt photo").disabled(importing)
    }.buttonStyle(Press()).padding(.horizontal, 6).frame(minHeight: 56)
      .background(Style.field, in: RoundedRectangle(cornerRadius: 18))
  }
  private var iconPicker: some View {
    ScrollView {
      VStack {
        SheetTop("Choose icon")
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5)) {
          ForEach(Badge.glyphs.keys.sorted(), id: \.self) { item in
            Button {
              icon = item
              icons = false
            } label: {
              Badge(item, 46)
            }.buttonStyle(Press())
          }
        }
        Button("Choose automatically") {
          icon = nil
          icons = false
        }.padding()
      }.panel()
    }.presentationDetents([.medium, .large]).sheetStyle()
  }
  private var amountFields: some View {
    VStack(spacing: 6) {
      HStack(spacing: 10) {
        Text("Amount").font(.face(14, .semibold)).foregroundStyle(Style.blue)
        Spacer(minLength: 0)
        Text(group.name).font(.face(14)).foregroundStyle(muted).lineLimit(1)
      }
      HStack(spacing: 8) {
        TextField("Amount", text: $price, prompt: Text("0.00").foregroundColor(muted))
          .keyboardType(.decimalPad)
          .font(.system(size: amountSize, weight: .semibold).monospacedDigit())
          .frame(minHeight: 54).accessibilityIdentifier("amount")
        Menu {
          Picker("Currency", selection: $currency) {
            ForEach(Group.locales.keys.sorted(), id: \.self) { Text($0).tag($0) }
          }
        } label: {
          HStack(spacing: 8) {
            Text(currency).font(.face(15, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            chevron
          }.frame(width: 86).frame(minHeight: 44)
            .background(Style.sheet, in: RoundedRectangle(cornerRadius: 14))
        }.accessibilityLabel("Currency, " + currency)
      }
      if foreign {
        TextField("Equivalent in " + group.currency, text: $converted).keyboardType(.decimalPad)
          .padding(.horizontal, 14).frame(minHeight: 48)
          .background(Style.sheet, in: RoundedRectangle(cornerRadius: 14))
      }
    }.padding(.horizontal, 18).padding(.vertical, 15)
      .background(formPanel, in: RoundedRectangle(cornerRadius: 21))
  }

  private var amountSize: CGFloat {
    price.count > 8 ? 22 : price.count > 6 ? 30 : 42
  }

  private func detail(_ title: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(.face(13, .medium)).foregroundStyle(muted)
      HStack(spacing: 4) {
        Text(value).font(.face(15, .semibold)).lineLimit(2).minimumScaleFactor(0.8)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        chevron
      }
    }.padding(.horizontal, 14).padding(.vertical, 10)
      .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
      .background(Style.field, in: RoundedRectangle(cornerRadius: 18))
      .contentShape(Rectangle())
  }

  private func personField(_ text: String, selection: Binding<String>, choices: [String])
    -> some View
  {
    Menu {
      Picker(text, selection: selection) {
        ForEach(choices, id: \.self) { who in Text(display(who)).tag(who) }
      }
    } label: {
      detail(text, display(selection.wrappedValue))
    }.accessibilityLabel(text + ", " + selection.wrappedValue)
  }

  private func display(_ person: String) -> String { person + (person == group.me ? " (Me)" : "") }

  private var dateField: some View {
    Button {
      calendar = true
    } label: {
      detail("When", date.formatted(.dateTime.month(.abbreviated).day().year()))
    }.buttonStyle(Press())
  }

  private var split: some View {
    let parts = shares
    let names = group.people.sorted { $0.lowercased() < $1.lowercased() }
    let remainder = total - parts.values.filter { $0 > 0 }.reduce(0, +)
    let incomplete = remainder == 0 && parts.values.contains(-1)
    return VStack(spacing: 4) {
      HStack(spacing: 8) {
        Text("Split").font(.face(18, .semibold))
        Text("\(members.count)/\(names.count)").font(.face(13, .medium)).foregroundStyle(muted)
        Spacer(minLength: 0)
        Menu {
          Picker("Split", selection: $custom) {
            Text("Equally").tag(false)
            Text("Exact amounts").tag(true)
          }
        } label: {
          HStack(spacing: 6) {
            Text(custom ? "Exact amounts" : "Equally").font(.face(15, .semibold))
            chevron
          }.foregroundStyle(Style.blue).frame(minHeight: 44)
        }
      }
      if members.isEmpty {
        Text("Select at least one person").font(.face(14, .medium))
          .foregroundStyle(Style.debt).frame(maxWidth: .infinity, alignment: .trailing)
      } else if custom {
        Text(incomplete ? "Enter each selected share" :
          group.money(abs(remainder)) + (remainder < 0 ? " over" : " remaining"))
          .font(.face(14, .medium))
          .foregroundStyle(remainder < 0 ? Style.debt : remainder == 0 && !incomplete ? Style.mint : muted)
          .frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, 4)
      }
      VStack(spacing: 0) {
        ForEach(names, id: \.self) { who in
          splitRow(who, cents: parts[who])
          if who != names.last { Color.white.opacity(0.09).frame(height: 1) }
        }
      }.padding(.horizontal, 14).background(Style.field, in: RoundedRectangle(cornerRadius: 18))
    }
  }

  private func splitRow(_ who: String, cents: Int?) -> some View {
    let on = included.contains(who)
    return HStack(spacing: 10) {
      Button {
        if on { included.remove(who) } else { included.insert(who) }
      } label: {
        HStack(spacing: 12) {
          RoundedRectangle(cornerRadius: 7).fill(on ? Style.blue : Style.sheet)
            .frame(width: 22, height: 22)
            .overlay {
              if on {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                  .foregroundStyle(Style.ink)
              }
            }
          Text(display(who)).font(.face(16)).foregroundStyle(on ? Color.white : muted)
            .lineLimit(2).multilineTextAlignment(.leading)
          Spacer(minLength: 0)
          if !custom || !on {
            Text(on ? group.money(cents ?? 0) : "—").font(heading).lineLimit(1)
              .minimumScaleFactor(0.7).foregroundStyle(on ? Color.white : muted)
          }
        }.frame(minHeight: 54).contentShape(Rectangle())
      }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
      if custom && on {
        TextField("0.00", text: Binding(get: { amounts[who] ?? "" }, set: { amounts[who] = $0 }))
          .keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(heading)
          .accessibilityLabel("Share for " + who + " in " + group.currency)
          .padding(.horizontal, 10).frame(width: 106).frame(minHeight: 44)
          .background(Style.sheet, in: RoundedRectangle(cornerRadius: 12))
      }
    }
  }

  private var saveButton: some View {
    Action(saveTitle, "checkmark") {
      saving = true
      let entry = Entry(
        id: id, title: name.trimmed.isEmpty ? "Transfer" : name.trimmed, amount: total,
        payer: payer, shares: shares,
        recipient: kind == .transfer ? recipient : nil, replaces: prior?.id,
        date: date.timeIntervalSince1970, author: group.me,
        kind: kind == .expense ? nil : kind, icon: icon, originalCurrency: foreign ? currency : nil,
        originalAmount: foreign ? price.cents : nil)
      Task {
        defer { saving = false }
        let folder = Album.folder(group.id)
        let url = folder.appending(path: id + ".jpg")
        do {
          if let receipt {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try await Album.save(receipt, to: url)
          }
          try await store.post(entry, to: group)
          dismiss()
        } catch {
          if receipt != nil { try? FileManager.default.removeItem(at: url) }
          self.error = error.localizedDescription
        }
      }
    }.disabled(!valid || store.busy || saving || importing)
  }
}
