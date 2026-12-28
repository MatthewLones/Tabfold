import SwiftUI

enum Style {
  static let ink = Color(red: 0.052, green: 0.055, blue: 0.064)
  static let sheet = Color(red: 0.109, green: 0.114, blue: 0.126)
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
      .sensoryFeedback(.impact(weight: .light), trigger: taps)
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
        Style.sheet,
        in: RoundedRectangle(cornerRadius: 25, style: .continuous))
  }
  func sheetStyle() -> some View {
    self.presentationCornerRadius(38).presentationBackground(Style.sheet)
      .presentationDragIndicator(.visible).preferredColorScheme(.dark)
  }
}

struct Badge: View {
  let symbol: String
  let side: CGFloat
  init(_ symbol: String, _ side: CGFloat) {
    self.symbol = symbol
    self.side = side
  }
  var accent: Color {
    switch symbol {
    case "tram.fill", "lightbulb.fill", "sun.max.fill", "cup.and.saucer.fill", "guitars.fill":
      return Color(red: 1, green: 0.77, blue: 0.39)
    case "creditcard.fill", "bed.double.fill", "wineglass.fill", "car.fill", "backpack.fill":
      return Color(red: 0.77, green: 0.7, blue: 1)
    case "fork.knife", "flame.fill", "heart.fill", "arrow.up.right",
      "takeoutbag.and.cup.and.straw.fill", "gift.fill", "ticket.fill":
      return Color(red: 1, green: 0.57, blue: 0.47)
    case "airplane", "arrow.uturn.left", "water.waves", "snowflake", "sailboat.fill", "map.fill",
      "train.side.front.car":
      return Color(red: 0.48, green: 0.79, blue: 1)
    default: return Style.mint
    }
  }
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: side * 0.35, style: .continuous)
    Image(systemName: symbol)
      .font(.system(size: side * 0.46, weight: .semibold))
      .symbolRenderingMode(.hierarchical)
      .foregroundStyle(accent)
      .frame(width: side, height: side)
      .background(
        LinearGradient(
          colors: [accent.opacity(0.19), accent.opacity(0.09)], startPoint: .topLeading,
          endPoint: .bottomTrailing), in: shape
      )
      .overlay(shape.strokeBorder(accent.opacity(0.12), lineWidth: 0.65))
  }
}
