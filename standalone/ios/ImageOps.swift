import UIKit
import ImageIO
import CoreImage

struct ImageOps {
    enum Failure: Error { case invalid, tooLarge, unreadable }

    private static func integer(_ value: Any, maxValue: Int = 8192) throws -> Int {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              let n = value as? Int, (0...maxValue).contains(n) else { throw Failure.invalid }
        return n
    }

    static func transform(_ args: [Any], cache: URL, crop: Bool = false) throws -> URL {
        guard args.count == 5, let raw = args[0] as? String, let url = URL(string: raw),
              url.isFileURL, (url.host ?? "").isEmpty, url.query == nil, url.fragment == nil else { throw Failure.invalid }
        let width = try integer(args[crop ? 3 : 1]), height = try integer(args[crop ? 4 : 2])
        let degrees: Int, flip: Bool, x: Int, y: Int
        if crop {
            guard width > 0, height > 0 else { throw Failure.invalid }
            x = try integer(args[1], maxValue: 32768)
            y = try integer(args[2], maxValue: 32768)
            degrees = 0
            flip = false
        } else {
            degrees = try integer(args[3])
            guard (width == 0) == (height == 0), [0,90,180,270].contains(degrees),
                  let flag = args[4] as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID() else { throw Failure.invalid }
            flip = flag.boolValue
            x = 0
            y = 0
        }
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
        let dest = folder.appendingPathComponent(UUID().uuidString + ".png")
        if crop {
            guard let input = CIImage(contentsOf: file, options: [.applyOrientationProperty: true]) else { throw Failure.unreadable }
            let rect = CGRect(x: input.extent.minX + CGFloat(x), y: input.extent.maxY - CGFloat(y + height),
                              width: CGFloat(width), height: CGFloat(height))
            guard input.extent.contains(rect) else { throw Failure.invalid }
            let context = CIContext(options: [.cacheIntermediates: false])
            guard let data = context.pngRepresentation(of: input.cropped(to: rect), format: .RGBA8,
                  colorSpace: CGColorSpaceCreateDeviceRGB()) else { throw Failure.unreadable }
            try data.write(to: dest, options: .atomic)
            return dest
        }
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
            context.scaleBy(x: flip ? -1 : 1, y: 1)
            UIImage(cgImage: image).draw(in: CGRect(x: -bounds.width / 2, y: -bounds.height / 2, width: bounds.width, height: bounds.height))
        }
        try data.write(to: dest, options: .atomic)
        return dest
    }
}

private final class ImageOutput {
    var file: URL?
    func remove() {
        if let file { try? FileManager.default.removeItem(at: file) }
        file = nil
    }
}

extension Modules {
    func installImageOps(cache: URL = .cachesDirectory,
                         queue: DispatchQueue = DispatchQueue(label: "dev.bloodnative.images", qos: .userInitiated)) {
        for method in ["transform", "crop"] {
            registerCancellable("image", method) { args, finish in
                let task = Progress(totalUnitCount: 1)
                let output = ImageOutput()
                queue.async {
                    if task.isCancelled { return }
                    do {
                        let url = try ImageOps.transform(args, cache: cache, crop: method == "crop")
                        output.file = url
                        var complete = false
                        defer { if !complete { output.remove() } }
                        if task.isCancelled { return }
                        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                              let width = info[kCGImagePropertyPixelWidth], let height = info[kCGImagePropertyPixelHeight] else {
                            throw ImageOps.Failure.unreadable
                        }
                        let data = try JSONSerialization.data(withJSONObject: ["uri": url.absoluteString, "width": width, "height": height])
                        complete = true
                        finish(true, 200, String(decoding: data, as: UTF8.self))
                    } catch ImageOps.Failure.invalid { finish(false, 400, "Expected a picker image and valid transform") }
                    catch ImageOps.Failure.tooLarge { finish(false, 413, "Image too large") }
                    catch ImageOps.Failure.unreadable { finish(false, 422, "Cannot decode image") }
                    catch { finish(false, 503, "Cannot write image") }
                }
                return {
                    task.cancel()
                    queue.async { output.remove() }
                }
            }
        }
    }
}
