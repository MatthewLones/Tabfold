import SwiftUI

@main
struct TabfoldApp: App {
  var body: some Scene {
    WindowGroup { Root().environment(Store.shared).preferredColorScheme(.dark).tint(.white) }
  }
}

struct Root: View {
  @Environment(Store.self) var store
  @Environment(\.scenePhase) var phase
  @Environment(\.accessibilityReduceMotion) var reduced
  @AppStorage("haptics") var haptics = true
  var body: some View {
    @Bindable var store = store
    VStack(spacing: 0) {
      if let message = store.warning { Text(message).foregroundStyle(.orange).font(.footnote) }
      TabView(selection: $store.page) {
        Home().tag(Page.home)
        Groups().tag(Page.groups)
        History().tag(Page.history)
        SettingsView().tag(Page.settings)
      }.tabViewStyle(.page(indexDisplayMode: .never))
        .animation(reduced ? nil : .smooth(duration: 0.225), value: store.page)
      Dock(selected: $store.page)
    }.background(Style.ink.ignoresSafeArea())
      .sensoryFeedback(.success, trigger: store.pulse) { _, _ in haptics }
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

struct Groups: View {
  @Environment(Store.self) var store
  @State var create = false
  @State var join = false
  @State var error = ""
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Heading("Groups")
        ForEach([false, true], id: \.self) { archived in
          if archived && store.groups.contains(where: \.archived) {
            Text("Archived").font(.headline)
          }
          ForEach(store.groups.filter { $0.archived == archived }) { g in
            HStack {
              Button {
                store.choose(g)
              } label: {
                HStack {
                  RowIcon(g.sample ? "sun.max.fill" : "person.2.fill").foregroundStyle(Style.mint)
                  VStack(alignment: .leading, spacing: 6) {
                    Text(g.name).font(.headline)
                    Text("\(g.people.count) people · \(g.currency)" + (g.sample ? " · Sample" : ""))
                      .font(.footnote).foregroundStyle(.secondary)
                  }
                  Spacer(minLength: 0)
                  Text(g.money(g.mine)).font(.subheadline.bold()).foregroundStyle(
                    g.mine >= 0 ? Style.mint : .orange)
                }.contentShape(Rectangle())
              }.buttonStyle(Press())
              Menu {
                Button(archived ? "Restore" : "Archive") {
                  var copy = g
                  copy.archived.toggle()
                  do { try store.update(copy) } catch { self.error = error.localizedDescription }
                }
              } label: {
                Image(systemName: "ellipsis").frame(width: 34, height: 44)
              }.accessibilityLabel("Group options")
            }.plate()
          }
        }
        if !error.isEmpty { Text(error).foregroundStyle(.orange) }
        Action("New group", "plus") { create = true }
        Action("Join a group", "link", light: false) { join = true }
      }.padding(.horizontal, 20)
    }.sheet(isPresented: $create) { NewGroup().sheetStyle() }
      .sheet(isPresented: $join) { Join().sheetStyle() }
  }
}

struct History: View {
  @Environment(Store.self) var store
  @State var search = ""
  @State var detail: Entry?
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 10) {
        Heading("History")
        if let g = store.current {
          Button {
            store.page = .groups
          } label: {
            Label(g.name, systemImage: "chevron.down").foregroundStyle(Style.mint)
          }
          TextField("Find a bill or payer", text: $search).field().padding(.vertical, 6)
          let old = Set(g.entries.compactMap(\.replaces))
          let list = g.entries.reversed().filter {
            search.isEmpty || ($0.title + " " + $0.payer).localizedCaseInsensitiveContains(search)
          }
          if list.isEmpty { Text("No entries found.").foregroundStyle(.secondary) }
          ForEach(list) { e in
            Button {
              detail = e
            } label: {
              EntryRow(g: g, e: e, old: old.contains(e.id))
            }.buttonStyle(Press())
          }
          if !g.entries.isEmpty {
            ShareLink(item: export(g), subject: Text(g.name + " · Tabfold")) {
              Label("Share ledger as CSV", systemImage: "square.and.arrow.up").padding().frame(
                maxWidth: .infinity
              ).charcoalButton()
            }.buttonStyle(Press())
          }
        } else {
          Text("Select a group to view its history.").foregroundStyle(.secondary)
        }
      }.padding(.horizontal, 20)
    }.scrollDismissesKeyboard(.interactively).refreshable { await store.refresh() }
      .sheet(item: $detail) { e in
        if let g = store.current { EntryDetail(group: g, entry: e).sheetStyle() }
      }
  }
  func export(_ g: Group) -> String {
    let format: (String) -> String = { value in
      let unsafe = value.first.map { "=+-@\t\r".contains($0) } ?? false
      return "\"" + (unsafe ? "'" : "") + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    var rows = ["id,date,title,currency,cents,payer,recipient,replaces,author,agent,shares"]
    for e in g.entries {
      let shares = e.shares.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(
        separator: " | ")
      let fields = [
        e.id, e.when.ISO8601Format(), e.title, g.currency, String(e.amount), e.payer,
        e.recipient ?? "", e.replaces ?? "", e.author, String(e.agent), shares,
      ]
      rows.append(fields.map(format).joined(separator: ","))
    }
    return rows.joined(separator: "\r\n")
  }
}

struct SettingsView: View {
  @Environment(Store.self) var store
  @AppStorage("haptics") var haptics = true
  @State var show = false
  @State var remove = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Heading("Settings")
        Toggle(isOn: $haptics) { Label("Haptics", systemImage: "iphone.radiowaves.left.and.right") }
          .tint(Style.mint).plate()
        if let g = store.current {
          Button {
            show = true
          } label: {
            Detail(
              "person.badge.key.fill", "Members & agents",
              g.name + " · " + (g.server == nil ? "Local" : "Shared")
            ).plate()
          }.buttonStyle(Press()).sheet(isPresented: $show) { Connections(group: g).sheetStyle() }
        }
        Detail(
          "lock.fill", "Your history",
          "Shared groups sync to your chosen host. Local groups stay on this device. Share a copy from History before deleting the app."
        )
        if store.groups.contains(where: \.sample) {
          Button("Remove sample group") { remove = true }.foregroundStyle(.orange)
            .alert("Remove sample and its entries?", isPresented: $remove) {
              Button("Remove", role: .destructive) {
                do { try store.persist(store.groups.filter { !$0.sample }) } catch {
                  store.warning = error.localizedDescription
                }
              }
              Button("Cancel", role: .cancel) {}
            }
        }
        Text("Tabfold   /   1.0").foregroundStyle(.secondary).font(.caption.monospaced())
      }.padding(.horizontal, 20)
    }
  }
}
