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
    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    return background(Style.primary, in: shape).contentShape(shape)
  }
  func charcoalButton(prominent: Bool = false, radius: CGFloat = 100) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    return background(Color(white: prominent ? 0.14 : 0.10), in: shape)
      .overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.75)).contentShape(shape)
  }
}

enum Page: Int, CaseIterable {
  case groups, history, profile
  var title: String { ["Groups", "History", "Profile"][rawValue] }
  var icon: String {
    ["person.2.fill", "clock.arrow.circlepath", "person.crop.circle.fill"][rawValue]
  }
}

// The default button release tolerance can turn a short upward flick into a selection.
// Only a completed tap should change pages. VoiceOver retains its default action.
private struct TabTap: PrimitiveButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .gesture(
        DragGesture(minimumDistance: 0, coordinateSpace: .global).onEnded { gesture in
          let movement = gesture.translation
          let prediction = gesture.predictedEndTranslation
          guard abs(movement.height) < 6, abs(movement.width) < 10,
            abs(prediction.height) < 18, abs(prediction.width) < 24
          else { return }
          configuration.trigger()
        }
      )
      .accessibilityAction { configuration.trigger() }
  }
}

struct Dock: View {
  @Binding var selected: Page
  @Environment(\.accessibilityReduceMotion) var reduced
  @Environment(\.scenePhase) var phase
  var body: some View {
    GeometryReader { bounds in
      let slot = bounds.size.width / CGFloat(Page.allCases.count)
      ZStack(alignment: .leading) {
        RoundedRectangle(cornerRadius: 17).fill(Style.primary.opacity(0.20)).frame(width: slot, height: 54)
          .offset(x: CGFloat(selected.rawValue) * slot)
          .animation(reduced ? nil : .snappy(duration: 0.17), value: selected)
        HStack(spacing: 0) {
          ForEach(Page.allCases, id: \.self) { tab in
            Button {
              guard phase == .active, tab != selected else { return }
              selected = tab
            } label: {
              VStack(spacing: 2) {
                Image(systemName: tab.icon).font(.system(size: 21, weight: .medium))
                  .frame(height: 25)
                Text(tab.title).font(.face(11, .semibold)).minimumScaleFactor(0.68).lineLimit(1)
              }.frame(width: slot, height: 54).contentShape(Rectangle())
                .foregroundStyle(
                  selected == tab
                    ? Style.blue : Style.muted)
            }.buttonStyle(TabTap()).accessibilityIdentifier("tab.\(tab)").accessibilityLabel(
              tab.title
            )
            .accessibilityAddTraits(tab == selected ? .isSelected : [])
          }
        }
      }
    }.frame(height: 54).padding(5)
      .background(Style.sheet, in: RoundedRectangle(cornerRadius: 22))
      .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.07)))
      .padding(.horizontal, 20).padding(.top, 8)
      .sensoryFeedback(.selection, trigger: selected) { before, after in
        phase == .active && before != after
      }
  }
}

struct Profile: View {
  @Environment(Store.self) private var store
  @State private var joining = false
  @State private var connection: Group?
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 15) {
        Heading("Profile")
        if let g = store.current {
          HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill").font(.system(size: 46)).foregroundStyle(
              .secondary)
            VStack(alignment: .leading, spacing: 4) {
              Text(g.me).font(.face(19, .semibold))
              Text(g.name).foregroundStyle(Style.muted).font(.face(13))
            }
          }.plate()
        }
        Action("Join a group", "link", light: false) { joining = true }
        if store.groups.contains(where: { !$0.archived }) {
          Text("Agent connections").font(.face(17, .semibold)).padding(.top, 10)
          ForEach(store.groups.filter { !$0.archived }) { group in
            Button {
              connection = group
            } label: {
              HStack(spacing: 14) {
                Badge(group.symbol, 38)
                VStack(alignment: .leading, spacing: 4) {
                  Text(group.name).font(.face(16, .semibold))
                  Text(group.server == nil ? "Set up sharing" : "Manage access").font(.face(13))
                    .foregroundStyle(Style.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary).font(.caption.bold())
              }.plate()
            }.buttonStyle(Press())
          }
        }
        Link("Privacy policy", destination: URL(string: "https://github.com/MatthewLones/Tabfold/blob/main/PRIVACY.md")!)
          .font(.face(16, .medium)).foregroundStyle(Style.blue)
          .frame(maxWidth: .infinity, minHeight: 48)
          .accessibilityHint("Opens GitHub")
      }.padding(.horizontal, 20)
    }.sheet(isPresented: $joining) { Join().sheetStyle() }
      .sheet(item: $connection) { g in
        Connections(group: g, agentOnly: g.server != nil).sheetStyle()
      }
  }
}
