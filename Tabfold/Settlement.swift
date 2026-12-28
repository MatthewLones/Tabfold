import SwiftUI

struct Settlement: View {
  let group: Group
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var payment: Entry?
  @State private var error = ""
  @State private var scrolled = false
  @State private var saving = false
  private let blue = Color(red: 0, green: 0.55, blue: 1)
  private let amountFont = Font.system(.title2, design: .rounded, weight: .bold)

  private func shareText(_ item: Entry) -> String {
    "\(item.payer) owes \(item.recipient ?? "") \(group.money(item.amount)) \(group.currency)"
  }

  var body: some View {
    let payments = group.payments
    let own = payments.filter { $0.payer == group.me || $0.recipient == group.me }
    let others = payments.filter { $0.payer != group.me && $0.recipient != group.me }
    ScrollView {
      VStack(alignment: .leading, spacing: 6) {
        VStack(spacing: 6) {
          Text(group.balanceLabel).font(.body.weight(.medium))
          Text(group.money(abs(group.mine))).font(amountFont)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(group.mine < 0 ? Style.debt : Style.mint, in: Capsule())
        }.frame(maxWidth: .infinity).padding(.top, 80).padding(.bottom, 23)
        ForEach(own) { item in card(item, personal: true) }
        if !others.isEmpty {
          Text("Others").font(.system(.body, design: .rounded, weight: .semibold))
            .padding(.top, 24).padding(.bottom, 2)
          ForEach(others) { item in card(item, personal: false) }
        }
        if !error.isEmpty { Text(error).foregroundStyle(.orange).padding(.vertical, 12) }
      }.padding(.horizontal, 20).padding(.bottom, 24)
    }
    .onScrollGeometryChange(for: Bool.self) { geo in
      geo.contentOffset.y + geo.contentInsets.top > 88
    } action: { _, value in
      scrolled = value
    }
    .overlay(alignment: .top) {
      ZStack {
        if scrolled {
          Text("Reimbursement").font(.body.weight(.semibold))
        }
        HStack {
          Button {
            dismiss()
          } label: {
            Image(systemName: "xmark").font(.system(size: 21)).frame(width: 44, height: 44)
              .charcoalButton(prominent: true)
          }.buttonStyle(Press()).accessibilityLabel("Close").accessibilityIdentifier(
            "closeReimbursements")
          Spacer()
        }
      }.padding(20).background {
        if scrolled {
          LinearGradient(
            colors: [Style.sheet, Style.sheet.opacity(0.94), Style.sheet.opacity(0)],
            startPoint: .center, endPoint: .bottom)
        }
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if !payments.isEmpty {
        ShareLink(item: ([group.name] + payments.map(shareText)).joined(separator: "\n")) {
          Text("Share with your friends").font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(blue, in: Capsule())
            .overlay(Capsule().strokeBorder(.cyan, lineWidth: 0.7))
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

  private func card(_ item: Entry, personal: Bool) -> some View {
    let recipient = item.recipient ?? ""
    let from = item.payer + (item.payer == group.me ? " (me)" : "")
    let to = recipient + (recipient == group.me ? " (me)" : "")
    let request = item.payer == group.me ? "Invite to see balance" : "Invite to reimburse"
    return VStack(spacing: 0) {
      (Text(from).font(.body.bold()) + Text(" owes ").font(.footnote).foregroundColor(Style.muted)
        + Text(to).font(.body.bold()))
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
      Text(group.money(item.amount)).font(amountFont).padding(.top, 8)
      HStack(spacing: 8) {
        Button {
          payment = item
        } label: {
          Text("Mark as paid").frame(maxWidth: .infinity, minHeight: 26)
            .background(blue, in: RoundedRectangle(cornerRadius: 8))
            .padding(.vertical, 9).contentShape(Rectangle())
        }.disabled(saving || store.busy).accessibilityHint(shareText(item))
        ShareLink(item: group.name + "\n" + shareText(item)) {
          Text(request).foregroundStyle(blue).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(Color(white: 0.215), in: RoundedRectangle(cornerRadius: 8))
            .padding(.vertical, 9).contentShape(Rectangle())
        }
      }.font(.subheadline.bold()).buttonStyle(Press()).padding(.top, 7)
    }.frame(maxWidth: .infinity).padding(.horizontal, 15).padding(.top, 15).padding(.bottom, 7)
      .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 26))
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
