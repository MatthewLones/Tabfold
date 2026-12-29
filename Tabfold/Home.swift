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
  var body: some View {
    let count = g.people.count
    let net = g.mine
    let foot = g.entries.isEmpty ? "No entries yet" : g.balanceLabel
    let tint = net == 0 ? Style.muted : (net > 0 ? Style.mint : Style.debt)
    Button {
      store.choose(g)
    } label: {
      VStack(spacing: 15) {
        HStack(spacing: 13) {
          Badge(g.symbol, 36).frame(width: 52, height: 52)
            .background(Style.field, in: RoundedRectangle(cornerRadius: 16))
          VStack(alignment: .leading, spacing: 4) {
            Text(g.name).font(.face(19, .bold)).lineLimit(2)
            Text((count == 1 ? "Just you" : "\(count) people") + "  ·  " + g.currency
                 + (g.server == nil ? "" : "  ·  Shared"))
              .font(.face(13, .medium)).foregroundStyle(Style.muted)
          }.frame(maxWidth: .infinity, alignment: .leading)
          Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Style.muted)
        }
        Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
        HStack(spacing: 10) {
          Text("Total  ") + Text(g.money(g.total)).foregroundColor(.white).bold()
          Spacer(minLength: 0)
          Text(foot + (net == 0 ? "" : "  " + g.money(abs(net))))
            .foregroundStyle(tint).fontWeight(.semibold)
        }.font(.face(14)).foregroundStyle(Style.muted).monospacedDigit().minimumScaleFactor(0.8)
      }
      .padding(18).background(Style.sheet, in: RoundedRectangle(cornerRadius: 22))
      .contentShape(Rectangle())
    }.buttonStyle(Press()).accessibilityLabel(
      g.name + ", " + g.currency + ", total " + g.money(g.total) + ", " + foot
        + (net == 0 ? "" : " " + g.money(abs(net)))
    ).accessibilityIdentifier("group." + g.name)
  }
}

struct Groups: View {
  @Environment(Store.self) var store
  @State private var create = false
  @State private var joining = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Edensplit").font(.custom("Montserrat-Bold", size: 34, relativeTo: .largeTitle))
            .tracking(-1.2).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
          Spacer()
          if !store.groups.isEmpty {
            Button { create = true } label: {
              Image(systemName: "plus").font(.system(size: 22, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(Style.primary, in: RoundedRectangle(cornerRadius: 15))
            }.buttonStyle(Press()).accessibilityLabel("New group")
          }
        }.padding(.top, 22).padding(.bottom, 10)
        ForEach(store.groups.filter { !$0.archived }) { g in GroupCard(g: g) }
        if store.groups.isEmpty {
          VStack(alignment: .leading, spacing: 12) {
            Text("Your first group").font(.title2.bold())
            Text("Start with a home, a trip or a night out. Add friends whenever you’re ready.")
              .foregroundStyle(Style.muted)
            Action("Create a group", "plus") { create = true }.padding(.top, 8)
          }.plate()
        }
        Button { joining = true } label: {
          Text(store.groups.isEmpty ? "Join a group" : "Join with a code")
            .font(.face(16, .semibold)).foregroundStyle(Style.blue)
            .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(Press())
        if store.groups.contains(where: \.archived) {
          Text("Archived").font(Style.heading(22)).padding(.top, 12)
          ForEach(store.groups.filter(\.archived)) { g in GroupCard(g: g) }
        }
      }.padding(.horizontal, 20).padding(.bottom, 16)
    }.scrollIndicators(.hidden)
      .sensoryFeedback(.impact(weight: .light), trigger: create) { _, active in active && !store.groups.isEmpty }
      .sheet(isPresented: $create) { NewGroup().sheetStyle() }
      .sheet(isPresented: $joining) { Join().sheetStyle() }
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
        HStack(spacing: 12) {
          Badge(g.symbol, 40).accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(g.name).font(.system(size: 25, weight: .bold)).tracking(-0.6)
              .lineLimit(2).minimumScaleFactor(0.72).accessibilityIdentifier("groupTitle")
            Text("\(g.people.count) \(g.people.count == 1 ? "person" : "people")  ·  \(g.currency)")
              .font(.face(13, .medium)).foregroundStyle(Style.muted)
          }
          Spacer(minLength: 0)
          Button {
            store.page = .history
            store.path = []
          } label: {
            Image(systemName: "clock.arrow.circlepath").font(.system(size: 19, weight: .medium))
              .foregroundStyle(Style.blue).frame(width: 44, height: 44)
              .background(Style.sheet, in: RoundedRectangle(cornerRadius: 14))
          }.buttonStyle(Press()).accessibilityLabel("Group history")
        }
        sectionBar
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
      }.padding(.horizontal, 20).padding(.top, 12)
      switch section {
      case .expenses:
        ScrollView {
          VStack(spacing: 0) {
            if !finding {
              expenseSummary.padding(.top, 18)
              if g.people.count == 1 && !g.archived {
                Action("Add person", "person.badge.plus", light: false) {
                  if g.server == nil { edit = true } else { share = true }
                }.padding(.top, 12)
              }
            }
            Timeline(g: g, search: search)
          }.padding(.horizontal, 20)
        }.refreshable { await store.refresh() }.scrollDismissesKeyboard(.interactively)
      case .balances:
        GroupBalances(g: g, settling: $settling)
      case .photos:
        Album(group: g, picking: $photoPicker)
      }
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
    .sheet(isPresented: $add) { ExpenseForm(group: g) }
    .sheet(isPresented: $settling) { Settlement(group: g) }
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
  private var sectionBar: some View {
    HStack(spacing: 0) {
      ForEach(Section.allCases, id: \.self) { item in
        let active = item == section
        Button {
          section = item
        } label: {
          Text(item.rawValue).font(.face(15, .semibold))
            .foregroundStyle(active ? Style.blue : Style.muted)
            .lineLimit(1).minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
        }.buttonStyle(Press()).accessibilityAddTraits(active ? .isSelected : [])
      }
    }
    .overlay(alignment: .bottom) {
      GeometryReader { box in
        let slot = box.size.width / CGFloat(Section.allCases.count)
        let index = Section.allCases.firstIndex(of: section) ?? 0
        ZStack(alignment: .bottomLeading) {
          Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
          Capsule().fill(Style.blue).frame(width: slot, height: 3)
            .offset(x: slot * CGFloat(index))
            .animation(reduced ? nil : .snappy(duration: 0.2), value: index)
        }
      }.frame(height: 3).allowsHitTesting(false)
    }
  }

  private var expenseSummary: some View {
    let total = g.total
    let share = g.share
    return VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .bottom, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Group total").font(.face(13, .medium)).foregroundStyle(Style.muted)
          Text(g.money(total)).font(.system(size: 28, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.48)
        }.frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .trailing, spacing: 4) {
          Text("Your share").font(.face(13, .medium)).foregroundStyle(Style.muted)
          Text(g.money(share)).font(.system(size: 22, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Style.blue)
        }.frame(maxWidth: .infinity, alignment: .trailing)
      }
      // Income can put a net share outside the total. Never draw a misleading ratio.
      if total > 0 && share >= 0 && share <= total {
        LedgerBar(fraction: Double(share) / Double(total), tint: Style.blue)
      }
    }.padding(18).background(Style.sheet, in: RoundedRectangle(cornerRadius: 20))
  }

  private func bottomAction(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(title, systemImage: icon).font(.face(17, .semibold))
        .frame(maxWidth: .infinity, minHeight: 54).foregroundStyle(.white)
        .background(Style.primary,
                    in: RoundedRectangle(cornerRadius: 18))
    }.buttonStyle(Press()).accessibilityLabel(title)
      .padding(.horizontal, 20).padding(.vertical, 10)
      .background(Style.ink.ignoresSafeArea(edges: .bottom))
  }
}

struct LedgerBar: View {
  let fraction: Double
  let tint: Color

  var body: some View {
    GeometryReader { box in
      ZStack(alignment: .leading) {
        Capsule().fill(.white.opacity(0.12))
        if fraction > 0 {
          Capsule().fill(tint).frame(width: box.size.width * CGFloat(fraction))
        }
      }
    }.frame(height: 6).accessibilityHidden(true)
  }
}
