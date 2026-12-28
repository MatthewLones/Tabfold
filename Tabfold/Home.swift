import SwiftUI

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
            .foregroundStyle(Style.ink, Style.mint).font(.body)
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
                      item == icon ? Style.mint.opacity(0.16) : .clear,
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
      HStack(spacing: 15) {
        Badge(g.symbol, 54).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 5) {
          Text(g.name).font(.system(.title3, design: .rounded, weight: .semibold)).lineLimit(2)
          if balance {
            Text(g.balanceLabel).foregroundStyle(.secondary).font(.subheadline)
          } else {
            Text("\(g.people.count) people  ·  \(g.currency)" + (g.sample ? "  ·  Sample" : ""))
              .font(.subheadline).foregroundStyle(.secondary)
          }
        }
        Spacer(minLength: 0)
        if balance {
          Text(g.money(abs(g.mine))).font(.system(.headline, design: .rounded)).lineLimit(1)
            .minimumScaleFactor(0.6).foregroundStyle(
              g.mine < 0 ? Color.orange : g.mine > 0 ? Style.mint : .secondary)
        }
        Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundStyle(.tertiary)
      }.padding(.horizontal, 18).padding(.vertical, 14).frame(minHeight: 91)
        .background(Style.sheet, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(Rectangle())
    }.buttonStyle(Press()).accessibilityIdentifier((balance ? "balance." : "group.") + g.name)
  }
}

struct Groups: View {
  @Environment(Store.self) var store
  @State private var create = false
  @State private var join = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 12) {
          Image("Mark").resizable().frame(width: 40, height: 40).accessibilityHidden(true)
          Text("Tabfold").font(Style.heading(42)).tracking(-1.7).accessibilityAddTraits(.isHeader)
          Spacer()
          Button {
            join = true
          } label: {
            Label("Join", systemImage: "link").font(.subheadline.bold())
              .padding(.horizontal, 16).frame(minHeight: 44).charcoalButton()
          }.buttonStyle(Press()).accessibilityLabel("Join a group")
        }.padding(.top, 24).padding(.bottom, 12)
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
          Image(systemName: "plus").font(.system(size: 25, weight: .medium))
            .foregroundStyle(.black).frame(width: 58, height: 58).primarySurface()
        }.buttonStyle(Press()).padding(.trailing, 20).padding(.vertical, 6)
          .accessibilityLabel("New group")
      }.sensoryFeedback(.impact(weight: .light), trigger: create) { _, active in active }
      .sheet(isPresented: $create) { NewGroup().sheetStyle() }
      .sheet(isPresented: $join) { Join().sheetStyle() }
  }
}

struct AllBalances: View {
  @Environment(Store.self) var store
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Heading("Balances")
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
                "You’re owed", g.money(groups.reduce(0) { $0 + max(0, $1.mine) }), code, Style.mint)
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
  @State private var settling = false
  @FocusState private var focused: Bool
  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 8) {
        Badge(g.symbol, 58).accessibilityHidden(true)
        Text(g.name).font(Style.heading(32)).tracking(-0.9).multilineTextAlignment(.center)
          .lineLimit(2).minimumScaleFactor(0.65).accessibilityIdentifier("groupTitle")
        Picker("View", selection: $section) {
          ForEach(Section.allCases, id: \.self) { section in Text(section.rawValue).tag(section) }
        }.pickerStyle(.segmented).padding(.top, 7)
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
      }.padding(.horizontal, 20).padding(.bottom, 10)
      switch section {
      case .expenses:
        ScrollView {
          VStack(spacing: 0) {
            HStack(spacing: 0) {
              total("My expenses", g.share)
              Divider().frame(height: 32)
              total("Total expenses", g.total)
            }.padding(.vertical, 8)
            Timeline(g: g, search: search, history: false)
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
          ShareLink(item: g.csv, subject: Text(g.name + " · Tabfold")) {
            Label("Export CSV", systemImage: "square.and.arrow.up")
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
          if !g.payments.isEmpty {
            bottomAction("Settle up", "arrow.left.arrow.right") { settling = true }
          }
        case .photos: bottomAction("Add photo", "photo.badge.plus") { photoPicker = true }
        }
      }
    }
    .sensoryFeedback(.selection, trigger: section)
    .onChange(of: section) { _, _ in
      search = ""
      finding = false
    }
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
    Action(title, icon, action: action).frame(maxWidth: 212).padding(.top, 9).padding(.bottom, 6)
      .frame(maxWidth: .infinity).background(
        LinearGradient(
          colors: [Style.ink.opacity(0), Style.ink], startPoint: .top, endPoint: .center))
  }
  func total(_ title: String, _ value: Int) -> some View {
    VStack(spacing: 4) {
      Text(title).foregroundStyle(.secondary).font(.subheadline)
      Text(g.money(value)).font(.system(.title3, design: .rounded, weight: .semibold)).lineLimit(1)
        .minimumScaleFactor(0.55)
    }.frame(maxWidth: .infinity)
  }
}
