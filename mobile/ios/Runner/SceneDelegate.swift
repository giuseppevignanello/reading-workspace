import Flutter
import UIKit

// Copy external documents while the provider's security-scoped grant is valid.
// Receipts and copied originals survive Flutter startup and process recreation.
class SceneDelegate: FlutterSceneDelegate {
  private static let documentWorker = DispatchQueue(label: "com.quolivra.app.document-receipt")
  static var documentChannel: FlutterMethodChannel?
  private static var inbox: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("open_inbox", isDirectory: true)
  }

  static func pendingDocuments() throws -> [[String: String]] {
    try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
    return try FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
      .map { try JSONDecoder().decode([String: String].self, from: Data(contentsOf: $0)) }
  }

  static func acknowledgeDocument(_ id: String) throws {
    guard UUID(uuidString: id) != nil else { return }
    let receipt = inbox.appendingPathComponent(id + ".json")
    if FileManager.default.fileExists(atPath: receipt.path) {
      try FileManager.default.removeItem(at: receipt)
    }
    let original = inbox.appendingPathComponent(id)
    if FileManager.default.fileExists(atPath: original.path) {
      try FileManager.default.removeItem(at: original)
    }
  }

  private func receiveDocuments(_ contexts: Set<UIOpenURLContext>) {
    Self.documentWorker.async {
      for context in contexts where context.url.isFileURL {
        let url = context.url
        do {
          guard ["pdf", "epub", "mobi", "txt"].contains(url.pathExtension.lowercased()) else {
            throw NSError(domain: "OpenDocument", code: 1,
              userInfo: [NSLocalizedDescriptionKey: "Unsupported local file type."])
          }
          let scoped = url.startAccessingSecurityScopedResource()
          defer { if scoped { url.stopAccessingSecurityScopedResource() } }
          let id = UUID().uuidString
          let target = Self.inbox.appendingPathComponent(id)
          try FileManager.default.createDirectory(at: Self.inbox, withIntermediateDirectories: true)
          do {
            var coordinationError: NSError?
            var readError: Error?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readable in
              do {
                guard let input = InputStream(url: readable), let output = OutputStream(url: target, append: false) else {
                  throw CocoaError(.fileReadUnknown)
                }
                input.open(); output.open()
                defer { input.close(); output.close() }
                var buffer = [UInt8](repeating: 0, count: 65536)
                var total = 0
                while true {
                  let count = input.read(&buffer, maxLength: buffer.count)
                  if count < 0 { throw input.streamError ?? CocoaError(.fileReadUnknown) }
                  if count == 0 { break }
                  total += count
                  if total > 100 * 1024 * 1024 {
                    throw NSError(domain: "OpenDocument", code: 2,
                      userInfo: [NSLocalizedDescriptionKey: "Files must be at most 100 MiB."])
                  }
                  try buffer.withUnsafeBufferPointer { bytes in
                    var offset = 0
                    while offset < count {
                      let written = output.write(bytes.baseAddress! + offset, maxLength: count - offset)
                      if written <= 0 { throw output.streamError ?? CocoaError(.fileWriteUnknown) }
                      offset += written
                    }
                  }
                }
              } catch { readError = error }
            }
            if let error = coordinationError { throw error }
            if let error = readError { throw error }
            let receipt = ["id": id, "path": target.path, "filename": url.lastPathComponent]
            try JSONEncoder().encode(receipt).write(to: Self.inbox.appendingPathComponent(id + ".json"), options: .atomic)
          } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
          }
          DispatchQueue.main.async { Self.documentChannel?.invokeMethod("changed", arguments: nil) }
        } catch {
          DispatchQueue.main.async {
            let alert = UIAlertController(title: NSLocalizedString("Could not open document", comment: ""),
              message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            self.window?.rootViewController?.present(alert, animated: true)
          }
        }
      }
    }
  }

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    receiveDocuments(connectionOptions.urlContexts)
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    receiveDocuments(URLContexts)
    let remaining = Set(URLContexts.filter { !$0.url.isFileURL })
    if !remaining.isEmpty { super.scene(scene, openURLContexts: remaining) }
  }
}
