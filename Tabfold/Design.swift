import SwiftUI

enum Style {
  static let ink = Color(red: 9/255, green: 10/255, blue: 13/255)
  static let sheet = Color(red: 24/255, green: 26/255, blue: 32/255)
  static let field = Color(red: 35/255, green: 38/255, blue: 46/255)
  static let blue = Color(red: 131/255, green: 174/255, blue: 255/255)
  static let primary = Color(red: 54/255, green: 109/255, blue: 231/255)
  static let mint = Color(red: 95/255, green: 222/255, blue: 178/255)
  static let debt = Color(red: 255/255, green: 130/255, blue: 122/255)
  static let muted = Color(red: 162/255, green: 167/255, blue: 180/255)
  static func heading(_ size: CGFloat = 34) -> Font {
    .face(size, .bold)
  }
}

extension Font {
  static func face(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
    let style: TextStyle
    switch size {
    case ...11: style = .caption2
    case 12: style = .caption
    case 13: style = .footnote
    case 14: style = .subheadline
    case 15...16: style = .callout
    case 17: style = .body
    case 18...20: style = .title3
    case 21...24: style = .title2
    case 25...30: style = .title
    default: style = .largeTitle
    }
    return .system(style, weight: weight)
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
        .font(.body.weight(.semibold)).padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity).frame(minHeight: 56)
      if light {
        label.foregroundStyle(.white).primarySurface()
      } else {
        label.foregroundStyle(.white).charcoalButton(prominent: true, radius: 18)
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
        Text(title).font(.face(16, .semibold))
        Text(subtitle).font(.face(14)).foregroundStyle(.secondary).fixedSize(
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
  static let glyphs: [String: String] = [
    "house.fill": "🏠", "beach.umbrella.fill": "🏖️", "tram.fill": "🇵🇹", "wineglass.fill": "🥂",
    "airplane": "✈️", "tent.fill": "🏕️", "snowflake": "🎿", "cart.fill": "🛒", "mountain.2.fill": "🏔️",
    "birthday.cake.fill": "🎂", "sun.max.fill": "☀️", "flame.fill": "🔥", "gift.fill": "🎁",
    "car.fill": "🚕",
    "fork.knife": "🍽️", "soccerball": "⚽️", "guitars.fill": "🎸", "sailboat.fill": "⛵️",
    "leaf.fill": "🇨🇦",
    "map.fill": "🗺️", "water.waves": "🌊", "bicycle": "🚲", "backpack.fill": "🎒", "heart.fill": "❤️",
    "star.fill": "⭐️", "arrow.uturn.left": "↩️", "creditcard.fill": "💳", "cup.and.saucer.fill": "☕️",
    "bed.double.fill": "🛏️", "takeoutbag.and.cup.and.straw.fill": "🥡", "fuelpump.fill": "⛽️",
    "train.side.front.car": "🚆", "lightbulb.fill": "📅", "ticket.fill": "🎟️", "transfer": "💸",
    "paid": "✅",
  ]
  var body: some View {
    EmojiLabel(glyph: Self.glyphs[symbol] ?? symbol, side: side)
      .frame(width: side, height: side)
  }
}
private struct EmojiLabel: UIViewRepresentable {
  let glyph: String
  let side: CGFloat
  func makeUIView(context: Context) -> UILabel {
    let label = UILabel()
    label.textAlignment = .center
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return label
  }
  #if targetEnvironment(simulator)
    // Some runtimes resolve the emoji family to a placeholder face.
    private static let simulatorFace: CTFontDescriptor? = {
      guard let root = ProcessInfo.processInfo.environment["SIMULATOR_ROOT"] else { return nil }
      let file = URL(fileURLWithPath: root).appending(
        path: "System/Library/Fonts/CoreAddition/AppleColorEmoji-160px.ttc")
      return (CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])?
        .first
    }()
  #endif
  func updateUIView(_ label: UILabel, context: Context) {
    let size = side * 0.94
    label.font = .systemFont(ofSize: size)
    #if targetEnvironment(simulator)
      if let face = Self.simulatorFace {
        label.font = CTFontCreateWithFontDescriptor(face, size, nil) as UIFont
      }
    #endif
    label.text = glyph
  }
}
