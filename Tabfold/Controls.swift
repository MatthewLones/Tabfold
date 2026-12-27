import SwiftUI

struct Press: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduced
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .brightness(configuration.isPressed ? -0.065 : 0)
      .scaleEffect(configuration.isPressed && !reduced ? 0.955 : 1)
      .opacity(configuration.isPressed ? 0.94 : 1)
      .animation(
        reduced ? nil : .spring(response: 0.19, dampingFraction: 0.73),
        value: configuration.isPressed)
  }
}

extension View {
  func primarySurface() -> some View {
    fontDesign(.rounded)
      .background(
        LinearGradient(colors: [.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom),
        in: Capsule()
      )
      .overlay(Capsule().strokeBorder(.white.opacity(0.74)))

      .contentShape(Capsule())
  }

  func charcoalButton(prominent: Bool = false, radius: CGFloat = 100) -> some View {
    let frame = RoundedRectangle(cornerRadius: radius, style: .continuous)
    let colors = [Color(white: prominent ? 0.245 : 0.216), Color(white: prominent ? 0.15 : 0.153)]
    let edges = [Color.white.opacity(prominent ? 0.17 : 0.11), Color.white.opacity(0.04)]
    return fontDesign(.rounded)
      .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom), in: frame)
      .overlay(
        frame.strokeBorder(
          LinearGradient(colors: edges, startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
      )
      .shadow(
        color: .black.opacity(prominent ? 0.28 : 0.13), radius: prominent ? 3 : 1,
        y: prominent ? 2 : 1
      )
      .contentShape(frame)
  }
}

enum Page: Int, CaseIterable {
  case home, groups, history, settings
  var title: String { ["Home", "Groups", "History", "Settings"][rawValue] }
  var icon: String {
    ["house.fill", "person.2.fill", "clock.arrow.circlepath", "gearshape.fill"][rawValue]
  }
}

struct Dock: View {
  @Binding var selected: Page
  @AppStorage("haptics") private var haptics = true
  @Environment(\.accessibilityReduceMotion) private var reduced
  @GestureState private var preview: Page?
  @GestureState private var offset: CGSize = .zero
  private var target: Page { preview ?? selected }
  private var held: Bool { preview != nil }

  private func page(_ x: CGFloat, _ width: CGFloat) -> Page {
    let tabs = Page.allCases
    return tabs[min(tabs.count - 1, max(0, Int(x / max(1, width))))]
  }

  var body: some View {
    GeometryReader { size in
      let slot = size.size.width / CGFloat(Page.allCases.count)
      ZStack(alignment: .leading) {
        Capsule().fill(Color(red: 1, green: 0.993, blue: 0.965))
          .frame(width: slot, height: 42).offset(x: slot * CGFloat(selected.rawValue))
          .animation(reduced ? nil : .snappy(duration: 0.17), value: selected)
        Capsule().fill(.white.opacity(0.18)).shadow(color: .white.opacity(0.19), radius: 9)
          .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 0.6))
          .frame(width: slot, height: 42).offset(x: slot * CGFloat(target.rawValue))
          .opacity(target == selected ? 0 : 1)
          .animation(reduced ? nil : .snappy(duration: 0.11), value: target)
        HStack(spacing: 0) {
          ForEach(Page.allCases, id: \.self) { tab in
            Button {
              selected = tab
            } label: {
              Image(systemName: tab.icon).font(.system(size: 18, weight: .medium))
                .foregroundStyle(
                  selected == tab ? .black : .white.opacity(target == tab ? 1 : 0.86)
                )
                .frame(width: slot, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(tab.title)
              .accessibilityIdentifier("tab.\(tab)")
              .accessibilityAddTraits(selected == tab ? .isSelected : [])
          }
        }
      }
      .contentShape(Capsule())
      .highPriorityGesture(
        DragGesture(minimumDistance: 0)
          .updating($preview) { value, state, _ in state = page(value.location.x, slot) }
          .updating($offset) { value, state, _ in
            let mid = size.size.width / 2
            state = .init(
              width: 4 * tanh((value.location.x - mid) / max(mid, 1)),
              height: 5 * tanh(value.translation.height / 48))
          }
          .onEnded { selected = page($0.location.x, slot) })
    }
    .frame(height: 42).padding(4).frame(maxWidth: 430)
    .background {
      if #available(iOS 26, *) {
        Color.clear.glassEffect(.regular.tint(.black.opacity(0.28)), in: Capsule())
      } else {
        Capsule().fill(.thinMaterial).overlay(Capsule().fill(.black.opacity(0.28)))
      }
    }
    .overlay(Capsule().strokeBorder(.white.opacity(held ? 0.21 : 0.07), lineWidth: 0.75))
    .shadow(color: .white.opacity(held ? 0.13 : 0), radius: 11)
    .shadow(color: .black.opacity(0.24), radius: 12, y: 4)
    .scaleEffect(x: held && !reduced ? 1.034 : 1, y: held && !reduced ? 1.095 : 1)
    .animation(reduced ? nil : .spring(response: 0.25, dampingFraction: 0.76), value: held)
    .offset(reduced ? .zero : offset)
    .animation(reduced ? nil : .spring(response: 0.18, dampingFraction: 0.77), value: offset)
    .padding(.horizontal, 14).padding(.vertical, 8)
    .sensoryFeedback(.selection, trigger: target) { _, _ in haptics }
  }
}
