import SwiftUI

struct Join: View {
  @State private var code = ""
  @State private var error = ""
  @State private var waiting = false
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        SheetTop("Join a group")
        Text(
          "Paste your personal invitation from someone you trust. Only use the code for your name."
        ).foregroundStyle(.secondary)
        SecureField("Invitation code", text: $code).field().textContentType(.oneTimeCode)
        Text(error).foregroundStyle(.orange)
        Action("Join", "link") {
          waiting = true
          Task {
            defer { waiting = false }
            do {
              try await store.accept(Connection(code))
              dismiss()
            } catch { self.error = error.localizedDescription }
          }
        }.disabled(code.isEmpty || waiting)
      }.panel()
    }
  }
}

struct Connections: View {
  let group: Group
  var agentOnly = false
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State var code = ""
  @State var message = ""
  @State var issued = ""
  @State var waiting = false
  @State var confirm: String?
  @State private var confirmAgent = false
  @State private var personName = ""
  private var roster: [String] {
    store.groups.first(where: { $0.id == group.id })?.people ?? group.people
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 15) {
        SheetTop(agentOnly ? "Agent access" : group.server == nil ? "Share group" : "Invitations")
        Text(group.name).font(.headline)
        if group.server != nil && !agentOnly {
          if group.me == roster.first && roster.count < 50 {
            TextField("Name", text: $personName).field()
              .textInputAutocapitalization(.words)
              .accessibilityIdentifier("newMember")
            Action("Add person", "person.badge.plus") {
              let name = personName.trimmed
              waiting = true
              message = ""
              issued = ""
              Task {
                defer { waiting = false }
                do {
                  try await store.addPerson(name, to: group)
                  personName = ""
                } catch { message = error.localizedDescription }
              }
            }.disabled(personName.trimmed.isEmpty)
            Text(
              "Adding a person leaves past splits unchanged. Tap Invite to send their private code."
            )
            .font(.footnote).foregroundStyle(.secondary)
          }
          ForEach(roster, id: \.self) { person in
            HStack {
              Text(person + (person == group.me ? " (you)" : ""))
              Spacer()

              if group.me == roster.first && person != group.me {
                Button("Invite") { confirm = person }.foregroundStyle(Style.blue)
                  .accessibilityIdentifier("invite." + person)
              }
            }.frame(minHeight: 33)
          }
        }
        if group.server == nil {
          Detail(
            "link", "Set up sharing",
            "Enter a code from a trusted edensplit host. Group names and bill history will sync to that host. Photos stay on your phone."
          )
          SecureField("Host setup code", text: $code).field().textContentType(.oneTimeCode)
          Action("Share this group", "link") {
            waiting = true
            Task {
              defer { waiting = false }
              do {
                try await store.share(group, code: code)
                dismiss()
              } catch { message = error.localizedDescription }
            }
          }.disabled(code.isEmpty || group.archived)
          Link(
            "Server setup guide",
            destination: URL(string: "https://github.com/MatthewLones/Tabfold#sharing")!
          ).foregroundStyle(Style.blue)
        } else if agentOnly {
          Detail(
            "sparkles", "Agent access",
            "Anyone with this key can read the group history and add expenses as you without another prompt. They can’t edit, settle up or invite people. A new key replaces your old one."
          )
          Action("Create agent key", "key.fill") { confirmAgent = true }
            .alert("Allow AI access to \(group.name)?", isPresented: $confirmAgent) {
              Button("Cancel", role: .cancel) {}
              Button("Allow access") { issue(group.me, agent: true) }
            } message: {
              Text(
                "Sharing this key lets a third-party AI provider read names, balances and all past and future entries. It can add expenses as you. Revoking access won’t erase copies it kept. By continuing, you confirm everyone agrees."
              )
            }
          Action("Revoke agent access", "lock.fill", light: false) {
            issue(group.me, agent: true, revoke: true)
          }
        }
        if !message.isEmpty { Text(message).font(.callout).foregroundStyle(Style.blue) }
        if !issued.isEmpty {
          if agentOnly, let server = group.server, let key = issued.split(separator: "#").last {
            Text("MCP server").font(.face(14, .bold))
            Text(URL(string: server)!.appendingPathComponent("mcp").absoluteString)
              .textSelection(.enabled).font(.face(14)).plate()
            ShareLink(item: String(key)) {
              Label("Share bearer key", systemImage: "key").padding().charcoalButton()
            }
            Text("For a local stdio connection, use the complete private code as TABFOLD_CODE.")
              .font(.face(13)).foregroundStyle(.secondary)
          }
          ShareLink(item: issued) {
            Label("Share private code", systemImage: "square.and.arrow.up").padding()
              .charcoalButton()
          }
          Text("Anyone with this code has access. Send it privately.").font(.caption)
            .foregroundStyle(.secondary)
        }
      }.panel().disabled(waiting)
    }.alert(
      "Create invitation?",
      isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
      presenting: confirm
    ) { person in
      Button("Create invitation") { issue(person, agent: false) }
      Button("Cancel", role: .cancel) {}
    } message: { person in
      Text(
        "This gives \(person) access to the full group history and replaces any previous phone and agent keys for them."
      )
    }
  }
  func issue(_ person: String, agent: Bool, revoke: Bool = false) {
    waiting = true
    issued = ""
    message = ""
    Task {
      defer { waiting = false }
      do {
        let link = try Connection(group)
        let data = try JSONSerialization.data(
          withJSONObject: ["person": person, "agent": agent, "revoke": revoke] as [String: Any])
        let key: Connection.Key = try await link.send("keys", data)
        if !revoke { issued = link.address + "#" + key.token }
        message =
          revoke
          ? "Agent disconnected."
          : (agent
            ? "Use the key as a bearer token in your MCP client. Any previous key has expired."
            : "Invitation ready for " + person)
      } catch { message = error.localizedDescription }
    }
  }
}
