import PhotosUI
import SwiftUI

struct Album: View {
  let group: Group
  @Binding var picking: Bool
  @State private var selected = [PhotosPickerItem]()
  @State private var images = [URL]()
  @State private var current: URL?
  @State private var importing = false
  @State private var error = ""
  @State private var confirm = false

  static func folder(_ id: String) -> URL {
    URL.applicationSupportDirectory.appending(path: "Albums").appending(path: id)
  }
  static func removeFiles(_ id: String) {
    guard UUID(uuidString: id) != nil else { return }
    try? FileManager.default.removeItem(at: folder(id))
  }
  private var folder: URL { Self.folder(group.id) }
  func reload() {
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      images = try FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil
      )
      .filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    } catch { self.error = error.localizedDescription }
  }
  var body: some View {
    ScrollView {
      if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.orange) }
      if importing { ProgressView().padding() }
      if images.isEmpty && !importing {
        ContentUnavailableView(
          "No photos yet", systemImage: "photo.on.rectangle.angled",
          description: Text("Keep receipts and memories together on this iPhone.")
        )
        .padding(.top, 62)
      } else {
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5
        ) {
          ForEach(images, id: \.self) { url in
            Button {
              current = url
            } label: {
              Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { LocalPhoto(url: url, thumbnail: true) }
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(Press()).accessibilityLabel("Open photo")
          }
        }.padding(.horizontal, 20).padding(.top, 12)
        Text("On this iPhone only").font(.footnote).foregroundStyle(.secondary).padding()
      }
    }
    .onAppear { reload() }
    .photosPicker(
      isPresented: $picking, selection: $selected, maxSelectionCount: 12, matching: .images
    )
    .onChange(of: selected) { _, items in
      guard !items.isEmpty else { return }
      importing = true
      error = ""
      Task {
        for item in items {
          do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
              throw Problem("Image unavailable.")
            }
            let url = folder.appending(path: "\(Date.now.timeIntervalSince1970)-\(UUID()).jpg")
            try await Self.save(data, to: url)
          } catch { self.error = error.localizedDescription }
        }
        selected = []
        importing = false
        reload()
      }
    }
    .fullScreenCover(
      isPresented: Binding(get: { current != nil }, set: { if !$0 { current = nil } })
    ) {
      if let url = current {
        VStack {
          HStack {
            Button {
              current = nil
            } label: {
              Image(systemName: "xmark").frame(width: 44, height: 44).charcoalButton()
            }.accessibilityLabel("Close")
            Spacer()
            ShareLink(item: url) {
              Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
            }
            Button {
              confirm = true
            } label: {
              Image(systemName: "trash").frame(width: 44, height: 44)
            }.accessibilityLabel("Remove photo")
          }.padding()
          Spacer()
          LocalPhoto(url: url, thumbnail: false)
          Spacer()
        }.background(.black).preferredColorScheme(.dark).tint(.white)
          .alert("Remove this copy from the group?", isPresented: $confirm) {
            Button("Remove", role: .destructive) {
              do {
                try FileManager.default.removeItem(at: url)
                reload()
              } catch { self.error = error.localizedDescription }
              current = nil
            }
            Button("Cancel", role: .cancel) {}
          }
      }
    }
  }
  nonisolated static func save(_ data: Data, to url: URL) async throws {
    guard let photo = UIImage(data: data),
      let scaled = await photo.byPreparingThumbnail(ofSize: CGSize(width: 2400, height: 2400)),
      let jpg = scaled.jpegData(compressionQuality: 0.88)
    else { throw Problem("Could not save this image.") }
    try jpg.write(to: url, options: [.atomic, .completeFileProtection])
  }
}

private struct LocalPhoto: View {
  let url: URL
  let thumbnail: Bool
  @State private var image: UIImage?
  var body: some View {
    GroupPhotoContent.task(id: url) {
      guard let original = UIImage(contentsOfFile: url.path) else { return }
      if thumbnail {
        image = await original.byPreparingThumbnail(ofSize: CGSize(width: 420, height: 420))
      } else {
        image = original
      }
    }
  }
  @ViewBuilder private var GroupPhotoContent: some View {
    if let image {
      Image(uiImage: image).resizable().aspectRatio(contentMode: thumbnail ? .fill : .fit)
    } else {
      ProgressView()
    }
  }
}
