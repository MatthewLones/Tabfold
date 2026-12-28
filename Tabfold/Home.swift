import SwiftUI
import UniformTypeIdentifiers

struct IconPicker: View {
  @Binding var icon: String
  @State private var showing = false
  var body: some View {
    Button {
      showing = true
    } label: {
      Badge(icon, 54)
        .charcoalButton(radius: 18)
        .overlay(alignment: .bottomTrailing) {
          Image(systemName: "pencil.circle.fill").symbolRenderingMode(.palette)
            .foregroundStyle(Style.ink, Style.blue).font(.body)
        }
    }.buttonStyle(Press()).accessibilityLabel("Group icon")
      .sheet(isPresented: $showing) {
        ScrollView {
          VStack {
            SheetTop("Group icon")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
              ForEach(Group.icons, id: \.self) { item in
                Button {
                  icon = item
                  showing = false
                } label: {
                  Badge(item, 48).frame(maxWidth: .infinity, minHeight: 54)
                    .background(
                      item == icon ? Style.blue.opacity(0.16) : .clear,
                      in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(Press())
              }
            }
          }.panel()
        }.presentationDetents([.medium, .large]).sheetStyle()
      }
  }
}

struct GroupCard: View {
  @Environment(Store.self) private var store
  let g: Group
  var balance = false
  var body: some View {
    Button {
      store.choose(g, section: balance ? "Balances" : "Expenses")
    } label: {
      HStack(spacing: 14) {
        Badge(g.symbol, 54).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text(g.name).font(.face(17, .semibold)).tracking(-0.4).lineLimit(2)
          if balance {
            Text(g.balanceLabel).foregroundStyle(Style.muted).font(.face(13))
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
        if balance {
          Text(g.money(abs(g.mine))).font(.face(16, .bold)).lineLimit(1)
            .minimumScaleFactor(0.6).foregroundStyle(
              g.mine < 0 ? Style.debt : g.mine > 0 ? Style.blue : Style.muted)
        }
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(
          .white.opacity(0.27))
      }.padding(.horizontal, 20).frame(minHeight: 91)
        .background(Style.sheet, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(Rectangle())
    }.buttonStyle(Press()).accessibilityLabel(
      g.name + ", " + g.currency + ", " + g.balanceLabel + " " + g.money(abs(g.mine))
    ).accessibilityIdentifier((balance ? "balance." : "group.") + g.name)
  }
}

struct Groups: View {
  @Environment(Store.self) var store
  @State private var create = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        Text("tabfold").font(.face(38, .bold)).tracking(-1.0)
          .accessibilityAddTraits(.isHeader)
          .padding(.top, 52).padding(.bottom, 1)
        ForEach(store.groups.filter { !$0.archived }) { g in GroupCard(g: g) }
        if store.groups.isEmpty {
          ContentUnavailableView(
            "Your first group", systemImage: "person.2",
            description: Text(
              "Create a group to start splitting bills, or join one with an invitation.")
          ).padding(.top, 64)
        }
        if store.groups.contains(where: \.archived) {
          Text("Archived").font(Style.heading(26)).padding(.top, 20)
          ForEach(store.groups.filter(\.archived)) { g in GroupCard(g: g) }
        }
      }.padding(.horizontal, 20)
    }.scrollIndicators(.hidden)
      .safeAreaInset(edge: .bottom, alignment: .trailing) {
        Button {
          create = true
        } label: {
          Image(systemName: "plus").font(.system(size: 27, weight: .medium))
            .foregroundStyle(Color(red: 0.5, green: 1, blue: 1)).frame(width: 54, height: 54)
            .primarySurface()
        }.buttonStyle(Press()).padding(.trailing, 20).padding(.top, 6)
          .accessibilityLabel("New group")
      }.sensoryFeedback(.impact(weight: .light), trigger: create) { _, active in active }
      .sheet(isPresented: $create) { NewGroup().sheetStyle() }

  }
}

struct AllBalances: View {
  @Environment(Store.self) var store
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Heading("Requests")
        let active = store.groups.filter { !$0.archived }
        if active.isEmpty {
          ContentUnavailableView(
            "No active groups", systemImage: "person.2",
            description: Text("Create or restore a group to see balances."))
        }
        ForEach(Set(active.map(\.currency)).sorted(), id: \.self) { code in
          let groups = active.filter { $0.currency == code }
          if let g = groups.first {
            HStack(spacing: 12) {
              summary(
                "You’re owed", g.money(groups.reduce(0) { $0 + max(0, $1.mine) }), code, Style.blue)
              summary("You owe", g.money(groups.reduce(0) { $0 + max(0, -$1.mine) }), code, .orange)
            }.padding(.vertical, 4)
            ForEach(groups) { g in GroupCard(g: g, balance: true) }
          }
        }
      }.padding(.horizontal, 20)
    }.refreshable { await store.refreshAll() }
  }
  func summary(_ label: String, _ value: String, _ code: String, _ color: Color) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      Text(label).foregroundStyle(.secondary).font(.subheadline)
      Text(value).font(.system(size: 26, weight: .semibold, design: .rounded)).lineLimit(1)
        .minimumScaleFactor(0.5).foregroundStyle(color)
      Text(code).font(.caption.weight(.medium)).foregroundStyle(.secondary)
    }.plate()
  }
}

struct GroupPage: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @Environment(\.accessibilityReduceMotion) var reduced
  let g: Group
  enum Section: String, CaseIterable {
    case expenses = "Expenses"
    case balances = "Balances"
    case photos = "Photos"
  }
  @State private var section = Section.expenses
  @State private var search = ""
  @State private var finding = false
  @State private var add = false
  @State private var share = false
  @State private var agent = false
  @State private var edit = false
  @State private var remove = false
  @State private var failure = ""
  @State private var photoPicker = false
  @State private var exportType: UTType?
  @State private var settling = false
  @FocusState private var focused: Bool
  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 8) {
        Badge(g.symbol, 52).accessibilityHidden(true)
        Text(g.name).font(Style.heading(21)).tracking(-0.5).multilineTextAlignment(.center)
          .lineLimit(2).minimumScaleFactor(0.65).accessibilityIdentifier("groupTitle")
        Picker("View", selection: $section) {
          ForEach(Section.allCases, id: \.self) { section in Text(section.rawValue).tag(section) }
        }.pickerStyle(.segmented).padding(.top, 9)
        if finding {
          HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find a bill or payer", text: $search).focused($focused)
            Button {
              search = ""
              finding = false
            } label: {
              Image(systemName: "xmark.circle.fill")
            }
            .accessibilityLabel("Close search")
          }.field()
        }
        if g.archived { Text("Archived").foregroundStyle(.secondary).font(.footnote) }
        if !failure.isEmpty { Text(failure).foregroundStyle(.orange).font(.footnote) }
      }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 10)
      switch section {
      case .expenses:
        ScrollView {
          VStack(spacing: 0) {
            HStack(spacing: 0) {
              total("My expenses", g.share)

              total("Total expenses", g.total)
            }.padding(.horizontal, -20).padding(.vertical, 6)
            Timeline(g: g, search: search)
          }.padding(.horizontal, 20)
        }.refreshable { await store.refresh() }.scrollDismissesKeyboard(.interactively)
      case .balances:
        GroupBalances(g: g, settling: $settling)
      case .photos:
        Album(group: g, picking: $photoPicker)
      }
    }
    .onAppear {
      if store.initialSection == "Balances" { section = .balances }
      store.initialSection = ""
    }
    .background(Style.ink.ignoresSafeArea())
    .toolbar(.visible, for: .navigationBar)
    .toolbarBackground(Style.ink, for: .navigationBar)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if section == .expenses {
          Button {
            finding.toggle()
            if finding { focused = true } else { search = "" }
          } label: {
            Image(systemName: "magnifyingglass")
          }.accessibilityLabel("Search expenses")
        }
        Menu {
          if g.server == nil && !g.archived {
            Button {
              edit = true
            } label: {
              Label("Edit group", systemImage: "pencil")
            }
          }
          Button {
            store.page = .history
            store.path = []
          } label: {
            Label("Group history", systemImage: "clock.arrow.circlepath")
          }
          Menu("Export history", systemImage: "square.and.arrow.up") {
            ExportOptions(type: $exportType)
          }
          if !g.archived {
            Button {
              share = true
            } label: {
              Label(
                g.server == nil ? "Share group" : "Invitations", systemImage: "person.badge.plus")
            }
            if g.server != nil {
              Button {
                agent = true
              } label: {
                Label("Agent access", systemImage: "key")
              }
            }
          }
          Button {
            archive()
          } label: {
            Label(g.archived ? "Restore" : "Archive", systemImage: "archivebox")
          }
          if g.sample && g.server == nil {
            Button(role: .destructive) {
              remove = true
            } label: {
              Label("Remove sample", systemImage: "trash")
            }
          }
        } label: {
          Image(systemName: "ellipsis")
        }.accessibilityLabel("Group options")
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if !g.archived && !finding {
        switch section {
        case .expenses:
          bottomAction("Add expense", "plus") { add = true }.accessibilityIdentifier("addExpense")
        case .balances:
          EmptyView()
        case .photos: bottomAction("Add photo", "photo.badge.plus") { photoPicker = true }
        }
      }
    }
    .sensoryFeedback(.selection, trigger: section)
    .sensoryFeedback(.impact(weight: .light), trigger: add) { _, on in on }
    .sensoryFeedback(.impact(weight: .light), trigger: photoPicker) { _, on in on }
    .onChange(of: section) { _, _ in
      search = ""
      finding = false
    }
    .exportHistory(g, type: $exportType)
    .sheet(isPresented: $add) { ExpenseForm(group: g).sheetStyle() }
    .sheet(isPresented: $settling) { Settlement(group: g).sheetStyle() }
    .sheet(isPresented: $share) { Connections(group: g).sheetStyle() }
    .sheet(isPresented: $agent) { Connections(group: g, agentOnly: true).sheetStyle() }
    .sheet(isPresented: $edit) { EditGroup(group: g).sheetStyle() }
    .alert("Remove this sample and its entries?", isPresented: $remove) {
      Button("Remove", role: .destructive) {
        do {
          try store.persist(store.groups.filter { $0.id != g.id })
          store.path = []
          Album.removeFiles(g.id)
        } catch { failure = error.localizedDescription }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Any bills and photos you added to this sample will also be deleted.")
    }
  }
  func archive() {
    var next = g
    next.archived.toggle()
    do {
      try store.update(next)
      dismiss()
    } catch { failure = error.localizedDescription }
  }
  func bottomAction(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).font(.face(16, .semibold)).tracking(-0.45).padding(.horizontal, 16)
        .frame(minHeight: 48).charcoalButton()
    }.buttonStyle(Press()).padding(.top, 18).padding(.bottom, -6)
      .frame(maxWidth: .infinity).background(
        LinearGradient(
          colors: [.black.opacity(0), .black.opacity(0.96)], startPoint: .top, endPoint: .center
        ).ignoresSafeArea(edges: .bottom))
  }
  func total(_ title: String, _ value: Int) -> some View {
    VStack(spacing: 2) {
      Text(title).foregroundStyle(Style.muted).font(.face(12))
      Text(g.money(value)).font(.face(17, .bold)).lineLimit(1)
        .minimumScaleFactor(0.55)
    }.frame(maxWidth: .infinity)
  }
}
