import Foundation
import UniformTypeIdentifiers
import ImageIO

enum PickFailure: Error {
    case invalid, tooLarge
}

struct PickOptions {
    let images: Bool
    let limit: Int
    let types: [UTType]

    init(_ args: [Any], images: Bool) throws {
        guard args.count <= 1, let options = (args.first ?? [String: Any]()) as? [String: Any] else { throw PickFailure.invalid }
        self.images = images
        let multiple = options["multiple"] ?? options["allowsMultipleSelection"] ?? false
        guard let many = multiple as? Bool, options["copyToCacheDirectory"] as? Bool != false,
              let count = (options["selectionLimit"] ?? 0) as? Int, (0...10).contains(count) else { throw PickFailure.invalid }
        limit = many ? (count == 0 ? 10 : count) : 1
        if images {
            types = [.image]
        } else {
            let type = options["type"] ?? "*/*"
            guard let values = (type as? String).map({ [$0] }) ?? type as? [String], !values.isEmpty else { throw PickFailure.invalid }
            types = try values.map { mime in
                switch mime {
                case "*/*": return .data
                case "image/*": return .image
                case "text/*": return .text
                case "audio/*": return .audio
                case "video/*": return .movie
                default:
                    guard mime.range(of: "^[A-Za-z0-9][A-Za-z0-9._+-]*/[A-Za-z0-9][A-Za-z0-9._+-]*$", options: .regularExpression) != nil,
                          let t = UTType(mimeType: mime) else { throw PickFailure.invalid }
                    return t
                }
            }
        }
    }
}

final class PickBatch {
    private let directory: URL
    private var remaining: Int
    private(set) var assets: [[String: Any]] = []

    init(root: URL = .cachesDirectory, bytes: Int = 32 * 1024 * 1024) {
        directory = root.appendingPathComponent("Picks/" + UUID().uuidString, isDirectory: true)
        remaining = bytes
    }

    func remove() { try? FileManager.default.removeItem(at: directory) }

    func add(_ source: URL, images: Bool) throws {
        let fm = FileManager.default
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard source.isFileURL, values.isRegularFile == true, values.isSymbolicLink != true else { throw PickFailure.invalid }
        guard (values.fileSize ?? 0) <= remaining else { throw PickFailure.tooLarge }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let type = UTType(filenameExtension: source.pathExtension)
        let dest = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(type?.preferredFilenameExtension ?? "bin")
        guard fm.createFile(atPath: dest.path, contents: nil) else { throw PickFailure.invalid }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: dest)
        defer { try? output.close() }
        var size = 0
        while let chunk = try input.read(upToCount: 65536), !chunk.isEmpty {
            guard chunk.count <= remaining else { throw PickFailure.tooLarge }
            try output.write(contentsOf: chunk)
            size += chunk.count
            remaining -= chunk.count
        }
        var item: [String: Any] = ["uri": dest.absoluteString, "name": source.lastPathComponent, "size": size,
                                  "mimeType": type?.preferredMIMEType ?? "application/octet-stream"]
        if images {
            guard let image = CGImageSourceCreateWithURL(dest as CFURL, nil),
                  let info = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                  let width = info[kCGImagePropertyPixelWidth], let height = info[kCGImagePropertyPixelHeight] else { throw PickFailure.invalid }
            item["width"] = width
            item["height"] = height
            item["type"] = "image"
            item["fileSize"] = size
            item["fileName"] = source.lastPathComponent
        }
        assets.append(item)
    }
}

#if canImport(UIKit)
import UIKit
import PhotosUI

extension Modules {
    func installPickers(root: UIView) {
        let host = PickerHost(root)
        for (module, method, images) in [("imagePicker", "pick", true), ("documentPicker", "pick", false),
                                         ("ExponentImagePicker", "launchImageLibraryAsync", true),
                                         ("ExpoDocumentPicker", "getDocumentAsync", false)] {
            registerCancellable(module, method) { args, finish in
                host.present(args, images: images, finish: finish)
            }
        }
    }
}

private final class PickerHost: NSObject, UIDocumentPickerDelegate, PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    private weak var root: UIView?
    private weak var active: UIViewController?
    private var reply: Modules.Reply?
    private var limit = 1
    private var batch: PickBatch?
    private let worker = DispatchQueue(label: "blood.native.picks", qos: .userInitiated)

    init(_ root: UIView) { self.root = root }

    func present(_ args: [Any], images: Bool, finish: @escaping Modules.Reply) -> (() -> Void)? {
        guard let options = try? PickOptions(args, images: images) else { finish(false, 400, "Invalid picker options"); return nil }
        guard let presenter = root?.window?.rootViewController else { finish(false, 503, "No window"); return nil }
        guard reply == nil, presenter.presentedViewController == nil else { finish(false, 409, "Picker busy"); return nil }
        limit = options.limit
        let controller: UIViewController
        if images {
            var config = PHPickerConfiguration()
            config.filter = .images
            config.selectionLimit = limit
            config.preferredAssetRepresentationMode = .current
            let picker = PHPickerViewController(configuration: config)
            picker.delegate = self
            controller = picker
        } else {
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: options.types, asCopy: false)
            picker.allowsMultipleSelection = limit > 1
            picker.delegate = self
            controller = picker
        }
        let request = PickBatch()
        reply = finish
        batch = request
        active = controller
        controller.presentationController?.delegate = self
        presenter.present(controller, animated: true)
        return { [weak self, weak controller, worker] in
            if let self, self.batch === request {
                self.reply = nil
                self.batch = nil
                self.active = nil
                controller?.dismiss(animated: true)
            }
            worker.async { request.remove() }
        }
    }

    private func done(_ request: PickBatch, error: Error? = nil) {
        guard batch === request else { worker.async { request.remove() }; return }
        let finish = reply
        active = nil
        batch = nil
        reply = nil
        if let error {
            worker.async { request.remove() }
            finish?(false, error as? PickFailure == .tooLarge ? 413 : 422, "Could not import selection")
        } else if request.assets.isEmpty {
            finish?(true, 200, #"{"canceled":true,"assets":null}"#)
        } else if let data = try? JSONSerialization.data(withJSONObject: ["canceled": false,"assets": request.assets] as [String: Any]) {
            finish?(true, 200, String(decoding: data, as: UTF8.self))
        } else {
            worker.async { request.remove() }
            finish?(false, 500, "Could not encode selection")
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        if active === presentationController.presentedViewController, let batch { done(batch) }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        if controller === active, let batch { done(batch) }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard controller === active, let request = batch else { return }
        active = nil
        guard urls.count <= limit else { done(request, error: PickFailure.tooLarge); return }
        worker.async {
            do {
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    try request.add(url, images: false)
                }
                DispatchQueue.main.async { self.done(request) }
            } catch { DispatchQueue.main.async { self.done(request, error: error) } }
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        guard picker === active, let request = batch else { return }
        active = nil
        picker.dismiss(animated: true)
        guard results.count <= limit else { done(request, error: PickFailure.tooLarge); return }
        next(results[...], request)
    }

    private func next(_ results: ArraySlice<PHPickerResult>, _ request: PickBatch) {
        guard batch === request, let result = results.first else { done(request); return }
        result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
            do {
                guard let url else { throw PickFailure.invalid }
                try self.worker.sync { try request.add(url, images: true) }
                DispatchQueue.main.async { self.next(results.dropFirst(), request) }
            } catch { DispatchQueue.main.async { self.done(request, error: error) } }
        }
    }
}
#endif
