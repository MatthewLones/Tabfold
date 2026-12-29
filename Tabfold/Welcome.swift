import SwiftUI

/// A practice bill lives only in this view. No group or connection is created.
struct Welcome: View {
  enum Destination: Int, Identifiable {
    case create, join
    var id: Int { rawValue }
  }

  let canStart: Bool
  let finish: (Destination?) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var step = 0
  @State private var friends = ["Alex", "Mia"]
  @State private var entered = false
  private var names: [String] { ["You"] + friends }
  private func amount(_ total: Int) -> String { "$\(total / names.count).00" }
  private var primary: String {
    if step == 0 { return "Try a split" }
    if step == 1 { return "See the history" }
    return canStart ? "Create a group" : "Open Edensplit"
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text("Edensplit").font(.custom("Montserrat-Bold", size: 23, relativeTo: .title2)).tracking(-0.8)
        Spacer()
        Button("Skip") { finish(nil) }.foregroundStyle(Style.muted).font(.body.weight(.medium))
          .frame(minWidth: 48, minHeight: 44).accessibilityIdentifier("welcome.skip")
      }.padding(.top, 8)
      HStack(spacing: 6) {
        ForEach(0..<3) { index in
          Capsule().fill(index <= step ? Style.blue : Style.field).frame(height: 4)
        }
      }.padding(.top, 14).accessibilityElement().accessibilityLabel("Step \(step + 1) of 3")
      GeometryReader { area in
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            if step == 0 {
              Image("Pizza").resizable().scaledToFit()
                .frame(maxHeight: min(295, area.size.height * 0.52))
                .frame(maxWidth: .infinity).accessibilityHidden(true)
                .scaleEffect(entered || reduced ? 1 : 0.88)
                .rotationEffect(.degrees(entered || reduced ? 0 : -7))
                .onAppear {
                  withAnimation(reduced ? nil : .spring(response: 0.54, dampingFraction: 0.77)) { entered = true }
                }
              title("One bill.", "Everyone’s share.")
              explanation("Split the cost of a dinner, a trip or a home. See who paid and what you owe, down to the cent.")
            } else if step == 1 {
              title("Who’s splitting?", nil)
              explanation("You paid $48 for pizza. Tap a friend to include or leave them out of this practice bill.")
              split
            } else {
              title("The bill changed.", "The original stays.")
              explanation("You spot a $6 discount. Edensplit keeps both entries in order and uses the corrected amount for balances.")
              timeline
              explanation("Export your history anytime. An AI assistant can add expenses only if you give it access.")
            }
          }.padding(.vertical, 20).frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .center)
        }.scrollIndicators(.hidden).id(step).transition(.opacity)
      }
      VStack(spacing: 8) {
        HStack(spacing: 12) {
          if step > 0 {
            Button {
              step -= 1
            } label: {
              Image(systemName: "chevron.left").font(.headline).frame(width: 54, height: 54)
                .background(Style.field, in: RoundedRectangle(cornerRadius: 18))
            }.accessibilityLabel("Back")
          }
          Button {
            if step < 2 { step += 1 }
            else { finish(canStart ? .create : nil) }
          } label: {
            Text(primary).font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 54).primarySurface()
          }.accessibilityIdentifier("welcome.next")
        }
        if canStart {
          Button("Join with a code") { finish(.join) }.accessibilityIdentifier("welcome.join")
            .font(.callout.weight(.semibold)).foregroundStyle(Style.blue).frame(minHeight: 44)
        }
      }.padding(.top, 10).padding(.bottom, 12)
    }.padding(.horizontal, 24).frame(maxWidth: 540).frame(maxWidth: .infinity)
      .foregroundStyle(.white).background(Style.ink.ignoresSafeArea())
      .buttonStyle(Press()).preferredColorScheme(.dark)
      .animation(reduced ? nil : .easeInOut(duration: 0.2), value: step)
      .sensoryFeedback(.selection, trigger: step)
      .sensoryFeedback(.selection, trigger: friends)
  }

  private func title(_ first: String, _ second: String?) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(first)
      if let second { Text(second).foregroundStyle(Style.blue) }
    }.font(.system(.largeTitle, weight: .bold)).tracking(-1.1)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 25)
      .accessibilityAddTraits(.isHeader)
  }

  private func explanation(_ text: String) -> some View {
    Text(text).font(.body).foregroundStyle(Style.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
      .padding(.top, 13)
  }

  private var split: some View {
    VStack(spacing: 0) {
      HStack {
        Image("Pizza").resizable().scaledToFit().frame(width: 36, height: 24).accessibilityHidden(true)
        Text("Pizza night")
        Spacer()
        Text("$48.00")
      }.font(.headline).padding(.bottom, 16)
      Divider()
      ForEach(["You", "Alex", "Mia"], id: \.self) { name in
        let included = names.contains(name)
        Button {
          if included { friends.removeAll { $0 == name } } else { friends.append(name) }
        } label: {
          HStack(spacing: 12) {
            Image(systemName: included ? "checkmark.circle.fill" : "circle")
              .foregroundStyle(name == "You" ? Style.muted : Style.blue)
              .font(.title2)
            Text(name).foregroundStyle(included ? .white : Style.muted)
            Spacer()
            Text(included ? amount(48) : "—").monospacedDigit()
          }.frame(minHeight: 52).contentShape(Rectangle())
        }.disabled(name == "You").accessibilityIdentifier("practice." + name)
          .accessibilityValue(included ? amount(48) : "Excluded")
      }
      Divider()
      HStack {
        Text("You’re owed")
        Spacer()
        Text("$\(48 - 48 / names.count).00").accessibilityIdentifier("practice.owed")
      }.font(.headline).foregroundStyle(Style.mint).padding(.top, 16)
    }.padding(18).background(Style.sheet, in: RoundedRectangle(cornerRadius: 22)).padding(.top, 24)
  }

  private var timeline: some View {
    VStack(spacing: 14) {
      ForEach(1...2, id: \.self) { index in
        HStack(spacing: 12) {
          Text("#\(index)").font(.footnote.bold()).foregroundStyle(Style.blue)
            .frame(width: 36, height: 36).background(Style.field, in: Circle())
          Text(index == 1 ? "Pizza night" : "Correction").font(.body.weight(.medium))
          Spacer()
          Text(index == 1 ? "$48.00" : "$42.00").strikethrough(index == 1)
            .foregroundStyle(index == 1 ? Style.muted : .white)
        }
      }
      Divider()
      HStack {
        Text("Your new share")
        Spacer()
        Text(amount(42))
      }.font(.headline).foregroundStyle(Style.mint)
    }.padding(18).background(Style.sheet, in: RoundedRectangle(cornerRadius: 22)).padding(.vertical, 16)
  }
}
