import Flutter
import ImageIO
import PDFKit
import PhotosUI
import UniformTypeIdentifiers

struct ChatFileError: Error { let message: String }

/// Checks and prepares attachments with the same limits as the Android app.
enum ChatFiles {
  static let maxFileBytes = 5 * 1024 * 1024
  // Photos are always resized, so camera originals may be larger than files.
  static let maxPhotoBytes = 40 * 1024 * 1024

  static func checkName(_ name: String) throws {
    let simple = name.range(of: "^[\\p{L}\\p{N}_()\\[\\] .-]+$", options: .regularExpression) != nil
    guard (1...120).contains(name.count), simple, !name.hasPrefix("."),
      name == name.trimmingCharacters(in: .whitespaces)
    else { throw ChatFileError(message: "Gunakan nama file sederhana, maksimal 120 karakter.") }
    let blocked = "\\.(exe|com|cmd|bat|js|mjs|vbs|ps1|sh|php[0-9]?|phtml|html?|svg|jar|scr|msi|zip|rar|7z)\\."
    guard name.range(of: blocked, options: [.regularExpression, .caseInsensitive]) == nil
    else { throw ChatFileError(message: "Ekstensi file tidak diizinkan.") }
  }

  static func pdf(_ data: Data) throws -> PDFDocument {
    guard data.starts(with: Data("%PDF-".utf8)) else {
      throw ChatFileError(message: "Isi file tidak cocok dengan PDF.")
    }
    guard let document = PDFDocument(data: data), !document.isLocked else {
      throw ChatFileError(message: "PDF rusak atau dikunci kata sandi. Pilih PDF lain.")
    }
    guard (1...10).contains(document.pageCount) else {
      throw ChatFileError(message: "PDF maksimal 10 halaman.")
    }
    return document
  }

  /// Longest side at most 1600 px and at most 1.8 megapixels.
  static func scale(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
    min(1600 / max(width, height), (1_800_000 / (width * height)).squareRoot())
  }

  static func render(_ document: PDFDocument, page number: Int) throws -> Data {
    guard (1...document.pageCount).contains(number), let page = document.page(at: number - 1) else {
      throw ChatFileError(message: "Halaman PDF tidak tersedia.")
    }
    let bounds = page.bounds(for: .cropBox)
    let turned = page.rotation % 180 != 0
    let width = turned ? bounds.height : bounds.width
    let height = turned ? bounds.width : bounds.height
    guard width > 0, height > 0 else { throw ChatFileError(message: "Halaman PDF tidak dapat dibaca.") }
    let ratio = scale(width, height)
    return try jpeg(CGSize(width: width * ratio, height: height * ratio)) { context, size in
      context.translateBy(x: 0, y: size.height)
      context.scaleBy(x: ratio, y: -ratio)
      page.draw(with: .cropBox, to: context)
    }
  }

  /// Any photo becomes an upright JPEG on white, without location or camera data.
  static func photo(_ data: Data, expected: UTType? = nil) throws -> Data {
    let invalid = ChatFileError(message: "Foto harus valid dan maksimal 50 megapiksel.")
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let type = CGImageSourceGetType(source) as String?,
      expected == nil || type == expected?.identifier,
      let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = info[kCGImagePropertyPixelWidth] as? CGFloat,
      let height = info[kCGImagePropertyPixelHeight] as? CGFloat,
      width >= 1, height >= 1, width * height <= 50_000_000
    else { throw invalid }
    let longest = max(1, max(width, height) * min(1, scale(width, height)))
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: Int(longest),
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw invalid }
    return try jpeg(CGSize(width: image.width, height: image.height)) { _, size in
      UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
    }
  }

  private static func jpeg(_ size: CGSize, draw: (CGContext, CGSize) -> Void) throws -> Data {
    let pixels = CGSize(width: max(1, size.width.rounded(.down)), height: max(1, size.height.rounded(.down)))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let data = UIGraphicsImageRenderer(size: pixels, format: format).jpegData(withCompressionQuality: 0.9) {
      UIColor.white.setFill()
      $0.fill(CGRect(origin: .zero, size: pixels))
      draw($0.cgContext, pixels)
    }
    guard !data.isEmpty else { throw ChatFileError(message: "Gambar tidak dapat diproses.") }
    return data
  }
}

/// iOS side of the `ifintract/chat_media` channel. Dictation is left to the
/// microphone key of the iOS keyboard.
final class ChatMediaBridge: NSObject {
  private let channel: FlutterMethodChannel
  private let worker = DispatchQueue(label: "ifintrack.chat-media", qos: .userInitiated)
  private var pending: FlutterResult?
  private var pdfs: [String: PDFDocument] = [:]  // Only used on `worker`.

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "ifintract/chat_media", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    let cacheId = arguments?["cacheId"] as? String ?? ""
    switch call.method {
    case "capabilities": result(["files": true, "speech": false])
    case "pick": pick(result)
    case "renderPage":
      let page = arguments?["page"] as? Int ?? 0
      background(result) {
        guard let document = self.pdfs[cacheId] else {
          throw ChatFileError(message: "Pilih ulang PDF untuk membaca halaman scan.")
        }
        return FlutterStandardTypedData(bytes: try ChatFiles.render(document, page: page))
      }
    case "release":
      background(result) {
        self.pdfs[cacheId] = nil
        return nil
      }
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func background(_ result: @escaping FlutterResult, _ task: @escaping () throws -> Any?) {
    worker.async {
      let value: Any?
      do { value = try task() } catch {
        let message = (error as? ChatFileError)?.message
          ?? "File rusak atau tidak dapat dibaca. Pilih PDF, JPG, atau PNG yang valid."
        value = FlutterError(code: "file_error", message: message, details: nil)
      }
      DispatchQueue.main.async { result(value) }
    }
  }

  private func pick(_ result: @escaping FlutterResult) {
    guard pending == nil else {
      return result(FlutterError(code: "busy", message: "Pemilih file masih terbuka.", details: nil))
    }
    guard let presenter = Self.presenter() else {
      return result(FlutterError(code: "unavailable", message: "Pemilih file tidak tersedia pada perangkat ini.", details: nil))
    }
    pending = result
    let menu = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
    menu.addAction(UIAlertAction(title: "Pilih foto", style: .default) { _ in
      var configuration = PHPickerConfiguration()
      configuration.filter = .images
      let picker = PHPickerViewController(configuration: configuration)
      picker.delegate = self
      self.present(picker, from: presenter)
    })
    menu.addAction(UIAlertAction(title: "Pilih file PDF atau gambar", style: .default) { _ in
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.pdf, .jpeg, .png], asCopy: true)
      picker.delegate = self
      self.present(picker, from: presenter)
    })
    menu.addAction(UIAlertAction(title: "Batal", style: .cancel) { _ in self.finish()?(nil) })
    if let popover = menu.popoverPresentationController, let view = presenter.view {
      popover.sourceView = view
      popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 0, height: 0)
      popover.permittedArrowDirections = []
    }
    presenter.present(menu, animated: true)
  }

  private func present(_ picker: UIViewController, from presenter: UIViewController) {
    picker.presentationController?.delegate = self
    presenter.present(picker, animated: true)
  }

  private func finish() -> FlutterResult? {
    defer { pending = nil }
    return pending
  }

  private static func presenter() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var top = scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
    while let next = top?.presentedViewController { top = next }
    return top
  }

  private func value(_ name: String, _ type: String, _ data: Data, cacheId: String? = nil) -> [String: Any] {
    var value: [String: Any] = ["name": name, "mediaType": type, "bytes": FlutterStandardTypedData(bytes: data)]
    value["cacheId"] = cacheId
    return value
  }
}

extension ChatMediaBridge: UIDocumentPickerDelegate {
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish()?(nil) }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = finish() else { return }
    guard let url = urls.first else { return result(nil) }
    background(result) {
      // The picker made a copy for the app; do not leave it behind.
      defer { try? FileManager.default.removeItem(at: url) }
      let name = url.lastPathComponent
      try ChatFiles.checkName(name)
      let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
      guard size > 0 else { throw ChatFileError(message: "File kosong. Pilih file yang berisi data.") }
      guard size <= ChatFiles.maxFileBytes else { throw ChatFileError(message: "Ukuran file maksimal 5 MB.") }
      let data = try Data(contentsOf: url)
      let photo = (name as NSString).deletingPathExtension + ".jpg"
      switch url.pathExtension.lowercased() {
      case "pdf":
        let id = UUID().uuidString
        self.pdfs[id] = try ChatFiles.pdf(data)
        return self.value(name, "application/pdf", data, cacheId: id)
      case "jpg", "jpeg": return self.value(photo, "image/jpeg", try ChatFiles.photo(data, expected: .jpeg))
      case "png": return self.value(photo, "image/jpeg", try ChatFiles.photo(data, expected: .png))
      default: throw ChatFileError(message: "Pilih PDF, JPG, JPEG, atau PNG.")
      }
    }
  }
}

extension ChatMediaBridge: PHPickerViewControllerDelegate {
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let result = finish() else { return }
    guard let provider = results.first?.itemProvider else { return result(nil) }
    provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
      self.background(result) {
        guard let data else { throw ChatFileError(message: "Foto tidak dapat dibaca. Pastikan foto sudah terunduh dari iCloud.") }
        guard data.count <= ChatFiles.maxPhotoBytes else { throw ChatFileError(message: "Ukuran foto terlalu besar.") }
        return self.value("foto.jpg", "image/jpeg", try ChatFiles.photo(data))
      }
    }
  }
}

extension ChatMediaBridge: UIAdaptivePresentationControllerDelegate {
  /// Swiping a picker away cancels it.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish()?(nil) }
}
