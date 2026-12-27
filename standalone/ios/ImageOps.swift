import UIKit
import ImageIO

struct ImageOps {
    enum Failure: Error { case invalid, tooLarge, unreadable }

    private static func integer(_ value: Any) throws -> Int {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              let n = value as? Int, (0...8192).contains(n) else { throw Failure.invalid }
        return n
    }

    static func transform(_ args: [Any], cache: URL) throws -> URL {
        guard args.count == 5, let raw = args[0] as? String, let url = URL(string: raw),
              url.isFileURL, (url.host ?? "").isEmpty, url.query == nil, url.fragment == nil,
              let flip = args[4] as? NSNumber, CFGetTypeID(flip) == CFBooleanGetTypeID() else { throw Failure.invalid }
        let width = try integer(args[1]), height = try integer(args[2]), degrees = try integer(args[3])
        guard (width == 0) == (height == 0), [0,90,180,270].contains(degrees) else { throw Failure.invalid }
        let file = url.standardizedFileURL.resolvingSymlinksInPath()
        let folder = file.deletingLastPathComponent()
        let picks = cache.resolvingSymlinksInPath().appendingPathComponent("Picks")
        guard folder.deletingLastPathComponent().path == picks.path,
              UUID(uuidString: folder.lastPathComponent) != nil,
              let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              info.isRegularFile == true else { throw Failure.invalid }
        guard let size = info.fileSize, size <= 32 * 1024 * 1024,
              width * height <= 8_000_000 else { throw Failure.tooLarge }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = metadata[kCGImagePropertyPixelWidth] as? Int,
              let h = metadata[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0 else { throw Failure.unreadable }
        guard w <= 32768, h <= 32768, w * h <= 64_000_000,
              width != 0 || (w * h <= 8_000_000 && max(w,h) <= 8192) else { throw Failure.tooLarge }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: width == 0 ? max(w,h) : min(4096, max(width,height))]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Failure.unreadable }
        let bounds = CGSize(width: width == 0 ? image.width : width, height: height == 0 ? image.height : height)
        let output = degrees % 180 == 0 ? bounds : CGSize(width: bounds.height, height: bounds.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let data = UIGraphicsImageRenderer(size: output, format: format).pngData { renderer in
            let context = renderer.cgContext
            context.translateBy(x: output.width / 2, y: output.height / 2)
            context.rotate(by: CGFloat(degrees) * .pi / 180)
            context.scaleBy(x: flip.boolValue ? -1 : 1, y: 1)
            UIImage(cgImage: image).draw(in: CGRect(x: -bounds.width / 2, y: -bounds.height / 2, width: bounds.width, height: bounds.height))
        }
        let dest = folder.appendingPathComponent(UUID().uuidString + ".png")
        try data.write(to: dest, options: .atomic)
        return dest
    }
}

extension Modules {
    func installImageOps() {
        let queue = DispatchQueue(label: "dev.bloodnative.images", qos: .userInitiated)
        registerCancellable("image", "transform") { args, finish in
            let task = Progress(totalUnitCount: 1)
            queue.async {
                if task.isCancelled { return }
                do {
                    let url = try ImageOps.transform(args, cache: .cachesDirectory)
                    defer { if task.isCancelled { try? FileManager.default.removeItem(at: url) } }
                    if task.isCancelled { return }
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                          let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                          let width = info[kCGImagePropertyPixelWidth], let height = info[kCGImagePropertyPixelHeight] else {
                        throw ImageOps.Failure.unreadable
                    }
                    let data = try JSONSerialization.data(withJSONObject: ["uri": url.absoluteString, "width": width, "height": height])
                    finish(true, 200, String(decoding: data, as: UTF8.self))
                } catch ImageOps.Failure.invalid { finish(false, 400, "Expected a picker image and valid transform") }
                catch ImageOps.Failure.tooLarge { finish(false, 413, "Image too large") }
                catch ImageOps.Failure.unreadable { finish(false, 422, "Cannot decode image") }
                catch { finish(false, 503, "Cannot write image") }
            }
            return { task.cancel() }
        }
    }
}
