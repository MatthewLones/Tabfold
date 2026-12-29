import SwiftUI

@main
struct TabfoldApp: App {
  var body: some Scene {
    WindowGroup {
      Root().environment(Store.shared).preferredColorScheme(.dark).tint(.white).font(.body)
        .background(PrivacyGuard().frame(width: 0, height: 0))
    }
  }
}

struct Root: View {
  @Environment(Store.self) var store
  @Environment(\.scenePhase) var phase
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    @Bindable var store = store
    NavigationStack(path: $store.path) {
      VStack(spacing: 0) {
        TabView(selection: $store.page) {
          Groups().tag(Page.groups)
          History().tag(Page.history)
          Profile().tag(Page.profile)
        }.tabViewStyle(.page(indexDisplayMode: .never))
          .animation(reduced ? nil : .smooth(duration: 0.225), value: store.page)
        Dock(selected: $store.page)
      }.background(Style.ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: String.self) { id in
          if let g = store.groups.first(where: { $0.id == id }) {
            GroupPage(g: g).id(id)
          }
        }
    }
    .sheet(item: $store.welcomeDestination) { destination in
      switch destination {
      case .create: NewGroup().sheetStyle()
      case .join: Join().sheetStyle()
      }
    }
    .safeAreaInset(edge: .top, spacing: 0) {
      if let message = store.warning { Text(message).foregroundStyle(.orange).font(.footnote) }
    }
    .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: store.path)
    .sensoryFeedback(.success, trigger: store.pulse)
    #if DEBUG && targetEnvironment(simulator)
      .task {
        let info = ProcessInfo.processInfo
        guard info.arguments.contains("-uiTesting"),
          let code = info.environment["TABFOLD_TEST_INVITE"],
          code.hasPrefix("http://127.0.0.1:")
        else { return }
        do { try await store.accept(Connection(code)) } catch {
          store.warning = error.localizedDescription
        }
      }
    #endif
    .task(id: "\(phase)-\(store.current?.id ?? "")-\(store.current?.server ?? "")") {
      guard phase == .active else { return }
      guard store.current?.server != nil else {
        await store.refresh()
        return
      }
      while !Task.isCancelled {
        await store.refresh()
        try? await Task.sleep(for: .seconds(8))
      }
    }
  }
}
