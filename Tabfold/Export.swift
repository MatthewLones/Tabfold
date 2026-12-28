import SwiftUI
import UniformTypeIdentifiers

private struct HistoryFile: FileDocument {
  static let readableContentTypes: [UTType] = [.commaSeparatedText, .json]
  let data: Data
  init(group: Group, type: UTType) throws {
    data = type == .json ? try group.historyJSON() : Data(group.csv.utf8)
  }
  init(configuration: ReadConfiguration) throws {
    guard let bytes = configuration.file.regularFileContents else {
      throw CocoaError(.fileReadCorruptFile)
    }
    data = bytes
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}

struct ExportOptions: View {
  @Binding var type: UTType?
  var body: some View {
    Button("Export CSV", systemImage: "tablecells") { type = .commaSeparatedText }
    Button("Export JSON", systemImage: "doc.text") { type = .json }
  }
}

private struct ExportHistory: ViewModifier {
  let group: Group?
  @Binding var type: UTType?
  @State private var file: HistoryFile?
  @State private var presenting = false
  @State private var failure: String?
  var filename: String {
    let name =
      group?.name.components(separatedBy: CharacterSet(charactersIn: "/:\n")).joined(separator: "-")
      ?? "edensplit"
    return name + " - History"
  }
  func body(content: Content) -> some View {
    content.onChange(of: type) { _, format in
      guard let group, let format else { return }
      do {
        file = try HistoryFile(group: group, type: format)
        presenting = true
      } catch {
        failure = error.localizedDescription
        type = nil
      }
    }.fileExporter(
      isPresented: $presenting, document: file, contentType: type ?? .commaSeparatedText,
      defaultFilename: filename
    ) { result in
      if case .failure(let error) = result { failure = error.localizedDescription }
    }.onChange(of: presenting) { _, open in
      if !open {
        file = nil
        type = nil
      }
    }.alert(
      "Couldn’t export history",
      isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
    ) {
      Button("OK") {}
    } message: {
      Text(failure ?? "")
    }
  }
}

extension View {
  func exportHistory(_ group: Group?, type: Binding<UTType?>) -> some View {
    modifier(ExportHistory(group: group, type: type))
  }
}
