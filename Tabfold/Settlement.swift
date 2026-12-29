import SwiftUI

struct Settlement: View {
  let group: Group
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var payment: Entry?
  @State private var error = ""
  @State private var saving = false
  private let amountFont = Font.system(.title2, design: .rounded, weight: .bold)

  private func shareText(_ item: Entry) -> String {
    "\(item.payer) owes \(item.recipient ?? "") \(group.money(item.amount)) \(group.currency)"
  }

  var body: some View {
    let payments = group.payments
    let own = payments.filter { $0.payer == group.me || $0.recipient == group.me }
    let others = payments.filter { $0.payer != group.me && $0.recipient != group.me }
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        VStack(alignment: .leading, spacing: 5) {
          Text(group.balanceLabel).font(.face(14, .medium)).foregroundStyle(Style.muted)
          Text(group.money(abs(group.mine))).font(.system(size: 28, weight: .bold, design: .rounded))
            .foregroundStyle(group.mine < 0 ? Style.debt : Style.mint)
        }.padding(.vertical, 12)
        ForEach(own) { item in card(item) }
        if !others.isEmpty {
          Text("Others").font(.system(.body, design: .rounded, weight: .semibold))
            .padding(.top, 24).padding(.bottom, 2)
          ForEach(others) { item in card(item) }
        }
        if !error.isEmpty { Text(error).foregroundStyle(.orange).padding(.vertical, 12) }
      }.padding(.horizontal, 20).padding(.bottom, 24)
    }
    .safeAreaInset(edge: .top, spacing: 0) {
      ZStack {
        Text("Reimbursements").font(.body.weight(.semibold))
        HStack {
          Button {
            dismiss()
          } label: {
            Image(systemName: "xmark").font(.system(size: 19)).frame(width: 44, height: 44)
              .charcoalButton(prominent: true)
          }.buttonStyle(Press()).accessibilityLabel("Close").accessibilityIdentifier(
            "closeReimbursements")
          Spacer()
        }
      }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 6).background(Style.sheet)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if !payments.isEmpty {
        ShareLink(item: ([group.name] + payments.map(shareText)).joined(separator: "\n")) {
          Text("Share with your friends").font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Style.primary, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(Press()).padding(.horizontal, 20).padding(.top, 18)
          .background(
            LinearGradient(
              colors: [Style.sheet.opacity(0), Style.sheet], startPoint: .top, endPoint: .center
            ).ignoresSafeArea())
      }
    }
    .background(Style.sheet)
    .presentationBackground(Style.sheet).presentationCornerRadius(40).presentationDragIndicator(
      .hidden
    )
    .preferredColorScheme(.dark).foregroundStyle(.white)
    .interactiveDismissDisabled(saving)
    .alert(
      "Record payment?",
      isPresented: Binding(get: { payment != nil }, set: { if !$0 { payment = nil } }),
      presenting: payment
    ) { item in
      Button("Record payment") { confirm(item) }
      Button("Cancel", role: .cancel) {}
    } message: { item in
      Text(
        "\(item.payer) paid \(item.recipient ?? "") \(group.money(item.amount)). This records the payment without moving money."
      )
    }
    .alert(
      "Couldn’t record payment",
      isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })
    ) {
      Button("OK") {}
    } message: {
      Text(error)
    }
  }

  private func card(_ item: Entry) -> some View {
    let recipient = item.recipient ?? ""
    let from = item.payer + (item.payer == group.me ? " (me)" : "")
    let to = recipient + (recipient == group.me ? " (me)" : "")
    let request = item.payer == group.me ? "Invite to see balance" : "Invite to reimburse"
    return VStack(alignment: .leading, spacing: 0) {
      (Text(from).font(.body.bold()) + Text(" owes ").font(.footnote).foregroundColor(Style.muted)
        + Text(to).font(.body.bold()))
        .fixedSize(horizontal: false, vertical: true)
      Text(group.money(item.amount)).font(amountFont).padding(.top, 8)
      HStack(spacing: 8) {
        Button {
          payment = item
        } label: {
          Text("Mark as paid").frame(maxWidth: .infinity, minHeight: 44)
            .background(Style.primary, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }.disabled(saving || store.busy).accessibilityHint(shareText(item))
        ShareLink(item: group.name + "\n" + shareText(item)) {
          Text(request).foregroundStyle(Style.blue).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Style.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
      }.font(.face(13, .bold)).buttonStyle(Press()).padding(.top, 14)
    }.frame(maxWidth: .infinity).padding(16)
      .background(Style.field, in: RoundedRectangle(cornerRadius: 18))
  }

  private func confirm(_ item: Entry) {
    guard !saving else { return }
    saving = true
    var entry = item
    entry.id = UUID().uuidString
    entry.date = Date.now.timeIntervalSince1970
    Task {
      defer { saving = false }
      do {
        try await store.post(entry, to: group)
        dismiss()
      } catch { self.error = error.localizedDescription }
    }
  }
}
