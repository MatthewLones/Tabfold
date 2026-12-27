import SwiftUI

enum Style {
  static let ink = Color(red: 0.105, green: 0.111, blue: 0.123)
  static let sheet = Color(red: 0.141, green: 0.15, blue: 0.163)
  static let mint = Color(red: 0.66, green: 0.92, blue: 0.82)
  static func heading(_ size: CGFloat = 44) -> Font {
    .system(size: size, weight: .semibold, design: .serif)
  }
}

struct Heading: View {
  var text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    HStack {
      Text(text).font(Style.heading()).tracking(-1.5).lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityAddTraits(.isHeader)
      Spacer()
    }.padding(.top, 20).padding(.bottom, 10)
  }
}

struct Action: View {
  let title: String
  let icon: String
  var light: Bool = true
  let action: () -> Void
  @Environment(\.isEnabled) private var enabled
  @AppStorage("haptics") private var haptics = true
  @State private var taps = 0
  init(_ title: String, _ icon: String, light: Bool = true, action: @escaping () -> Void) {
    self.title = title
    self.icon = icon
    self.light = light
    self.action = action
  }
  var body: some View {
    Button {
      taps += 1
      action()
    } label: {
      let label = Label(title, systemImage: icon)
        .font(.headline).padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity).frame(minHeight: 56)
      if light {
        label.foregroundStyle(.black).primarySurface()
      } else {
        label.foregroundStyle(.white).charcoalButton(prominent: true)
      }
    }.buttonStyle(Press()).opacity(enabled ? 1 : 0.52)
      .sensoryFeedback(.impact(weight: .light), trigger: taps) { _, _ in haptics }
  }
}

struct RowIcon: View {
  var name: String
  init(_ name: String) { self.name = name }
  var body: some View {
    Image(systemName: name).font(.system(size: 17, weight: .medium))
      .frame(width: 40, height: 40).charcoalButton(radius: 14).accessibilityHidden(true)
  }
}

struct Detail: View {
  let icon, title, subtitle: String
  init(_ icon: String, _ title: String, _ subtitle: String) {
    self.icon = icon
    self.title = title
    self.subtitle = subtitle
  }
  var body: some View {
    HStack(alignment: .top, spacing: 15) {
      RowIcon(icon)
      VStack(alignment: .leading, spacing: 5) {
        Text(title).font(.headline)
        Text(subtitle).font(.subheadline).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }.padding(.vertical, 9).accessibilityElement(children: .combine)
  }
}

extension View {
  func plate() -> some View {
    self.padding(17).frame(maxWidth: .infinity, alignment: .leading)
      .background(
        Color(red: 0.15, green: 0.16, blue: 0.171),
        in: RoundedRectangle(cornerRadius: 25, style: .continuous))
  }
  func sheetStyle() -> some View {
    self.presentationCornerRadius(38).presentationBackground(Style.sheet)
      .presentationDragIndicator(.visible).preferredColorScheme(.dark)
  }
}
