import PhotosUI
import SwiftUI

extension View {
  fileprivate func billField() -> some View {
    self.frame(maxWidth: .infinity, minHeight: 54)
      .background(Color(red: 0.172, green: 0.172, blue: 0.18), in: Capsule()).contentShape(
        Capsule())
  }
}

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
  private let heading = Font.system(.body, design: .rounded, weight: .semibold)
  private let muted = Color(white: 0.60)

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
  private var chevrons: some View {
    Image(systemName: "chevron.up.chevron.down").font(.system(size: 14, weight: .semibold))
      .foregroundStyle(Color(white: 0.40))
  }
  private func label(_ text: String) -> some View {
    Text(text).font(heading).frame(minHeight: 21).padding(.leading, 20)
  }
  private var header: some View {
    ZStack {
      Text(title).font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
      HStack {
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark").font(.system(size: 21)).frame(width: 44, height: 44)
            .charcoalButton(prominent: true)
        }.accessibilityLabel("Close")
        Spacer()
      }
    }.padding(.top, 20).padding(.bottom, 29)
  }
  var body: some View {
    VStack(spacing: 0) {
      header.padding(.horizontal, 20)
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Picker("Entry type", selection: $kind) {
            ForEach(
              Entry.Kind.allCases.filter {
                $0 != .transfer || (prior == nil && group.people.count > 1)
              }, id: \.self
            ) {
              type in
              Text(type.rawValue).tag(type)
            }
          }.pickerStyle(.segmented)
          label("Title").padding(.top, 32.5)
          titleFields.padding(.top, 6)
          label("Amount").padding(.top, 25)
          amountFields.padding(.top, 6)
          HStack(spacing: 8) {
            personField(
              kind == .income ? "Received by" : kind == .transfer ? "From" : "Paid by",
              selection: $payer, choices: group.people)
            dateField
          }.padding(.top, 35)
          if kind == .transfer {
            personField("To", selection: $recipient, choices: group.people.filter { $0 != payer })
              .padding(.top, 32)
          } else {
            split.padding(.top, 32)
          }
          if !error.isEmpty { Text(error).foregroundStyle(.orange).padding(.top, 12) }
          if !valid { saveButton.padding(.top, 20) }
        }.padding(.horizontal, 20).padding(.bottom, 16)
      }.scrollDismissesKeyboard(.interactively)
    }.font(.body).foregroundStyle(.white)
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if valid {
          saveButton.padding(.horizontal, 20).padding(.vertical, 6).background(Style.sheet)
        }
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
    HStack(spacing: 8) {
      TextField(kind == .transfer ? "Transfer" : "E.g. Drinks", text: $name)
        .accessibilityIdentifier("description").padding(.horizontal, 20).billField()
      Button {
        icons = true
      } label: {
        ZStack {
          if let icon {
            Badge(icon, 27)
          } else {
            Image(systemName: "face.smiling").font(.system(size: 18))
          }
        }.frame(width: 54, height: 54).background(Color(white: 0.175), in: Circle())
      }.accessibilityLabel("Choose icon")
      Button {
        source = true
      } label: {
        Image(systemName: receipt == nil ? "camera" : "checkmark.circle.fill")
          .font(.system(size: 17)).foregroundStyle(receipt == nil ? Color.white : Style.blue)
          .frame(width: 56, height: 54).background(Color(white: 0.175), in: Capsule())
      }.accessibilityLabel("Receipt photo").disabled(importing)
    }.buttonStyle(Press())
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
    VStack(spacing: 8) {
      HStack(spacing: 8) {
        Menu {
          Picker("Currency", selection: $currency) {
            ForEach(Group.locales.keys.sorted(), id: \.self) { Text($0).tag($0) }
          }
        } label: {
          HStack(spacing: 8) {
            Text(
              foreign
                ? currency
                : Locale(identifier: Group.locales[currency] ?? "en_CA").currencySymbol ?? currency
            )
            .font(heading).lineLimit(1).minimumScaleFactor(0.7)
            chevrons
          }.billField().frame(width: foreign ? 92 : 71)
        }.accessibilityLabel("Currency, " + currency)
        ZStack(alignment: .leading) {
          if price.isEmpty {
            (Text("0.")
              + Text("00").font(.system(size: 11, weight: .semibold, design: .rounded))
              .baselineOffset(5))
              .font(heading).foregroundStyle(Color(white: 0.40)).accessibilityHidden(true)
          }
          TextField("", text: $price).keyboardType(.decimalPad).font(heading)
            .accessibilityLabel("Amount").accessibilityIdentifier("amount")
        }.padding(.horizontal, 16).billField()
      }
      if foreign {
        TextField("Equivalent in " + group.currency, text: $converted).keyboardType(.decimalPad)
          .padding(.horizontal, 20).billField()
      }
    }
  }
  private func personField(_ text: String, selection: Binding<String>, choices: [String])
    -> some View
  {
    VStack(alignment: .leading, spacing: 6) {
      label(text)
      Menu {
        Picker(text, selection: selection) {
          ForEach(choices, id: \.self) { who in Text(display(who)).tag(who) }
        }
      } label: {
        HStack(spacing: 6) {
          Text(display(selection.wrappedValue)).lineLimit(1).minimumScaleFactor(0.72)
          Spacer(minLength: 0)
          chevrons
        }.padding(.horizontal, 20).billField()
      }.accessibilityLabel(text + ", " + selection.wrappedValue)
    }
  }
  private func display(_ person: String) -> String { person + (person == group.me ? " (Me)" : "") }
  private var dateField: some View {
    VStack(alignment: .leading, spacing: 6) {
      label("When").padding(.leading, -12)
      Button {
        calendar = true
      } label: {
        HStack(spacing: 6) {
          Text(date.formatted(.dateTime.month(.abbreviated).day().year())).lineLimit(1)
            .minimumScaleFactor(0.72)
          chevrons
        }.padding(.horizontal, 12).billField()
      }.buttonStyle(Press())
    }.frame(idealWidth: 164, maxWidth: 164)
  }
  private var split: some View {
    let parts = shares
    let names = group.people.sorted()
    return VStack(spacing: 6) {
      HStack {
        label("Split")
        Spacer()
        Menu {
          Picker("Split", selection: $custom) {
            Text("Equally").tag(false)
            Text("Exact amounts").tag(true)
          }
        } label: {
          HStack(spacing: 7) {
            Text(custom ? "Exact amounts" : "Equally").foregroundStyle(muted)
            chevrons
          }
        }.padding(.trailing, 16)
      }.frame(minHeight: 22)
      VStack(spacing: 0) {
        ForEach(names, id: \.self) { who in
          HStack(spacing: 10) {
            Button {
              if included.contains(who) { included.remove(who) } else { included.insert(who) }
            } label: {
              HStack(spacing: 17) {
                Image(systemName: included.contains(who) ? "checkmark.circle.fill" : "circle")
                  .symbolRenderingMode(.palette).foregroundStyle(
                    .white, included.contains(who) ? Style.blue.gradient : muted.gradient
                  )
                  .font(.system(size: 22)).frame(width: 24)
                Text(display(who)).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !custom, let cents = parts[who] {
                  Text(group.money(cents)).font(heading).lineLimit(1).minimumScaleFactor(0.7)
                }
              }.frame(minHeight: 53).contentShape(Rectangle())
            }.buttonStyle(Press()).accessibilityAddTraits(included.contains(who) ? .isSelected : [])
            if custom && included.contains(who) {
              TextField(
                "0.00", text: Binding(get: { amounts[who] ?? "" }, set: { amounts[who] = $0 })
              )
              .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 106).font(
                heading)
            }
          }
          if who != names.last { Color.white.opacity(0.09).frame(height: 1) }
        }
      }.padding(.horizontal, 20).background(
        Color(white: 0.175), in: RoundedRectangle(cornerRadius: 26))
      if custom {
        Text(group.money(total - parts.values.filter { $0 > 0 }.reduce(0, +)) + " remaining")
          .foregroundStyle(muted)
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
