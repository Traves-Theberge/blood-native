import UIKit

final class Modules {
    typealias Reply = (Bool, Int, String) -> Void
    func registerCancellable(_ name: String, _ method: String, _ call: @escaping ([Any], @escaping Reply) -> (() -> Void)?) {}
}

let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
let folder = root.appendingPathComponent("Picks/" + UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let source = folder.appendingPathComponent("input.png")
let format = UIGraphicsImageRendererFormat()
format.scale = 1
let data = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 1), format: format).pngData { ctx in
    UIColor.red.setFill()
    ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
    UIColor.blue.setFill()
    ctx.fill(CGRect(x: 1, y: 0, width: 1, height: 1))
}
try data.write(to: source)
let result = try ImageOps.transform([source.absoluteString,0,0,90,true], cache: root)
let image = UIImage(contentsOfFile: result.path)!.cgImage!
precondition(image.width == 1 && image.height == 2)
var rgba = [UInt8](repeating: 0, count: 8)
rgba.withUnsafeMutableBytes { storage in
    let context = CGContext(data: storage.baseAddress, width: 1, height: 2, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 2))
}
precondition(rgba[2] > 240 && rgba[4] > 240)
let resized = try ImageOps.transform([result.absoluteString,6,3,0,false], cache: root)
precondition(UIImage(contentsOfFile: resized.path)!.size == CGSize(width: 6, height: 3))
let outside = root.appendingPathComponent("outside.png")
try data.write(to: outside)
let link = folder.appendingPathComponent("link.png")
try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
func reject(_ args: [Any], _ expected: ImageOps.Failure) {
    do { _ = try ImageOps.transform(args, cache: root); fatalError("accepted invalid image") }
    catch { precondition(error as? ImageOps.Failure == expected) }
}
reject([link.absoluteString,0,0,0,false], .invalid)
reject([outside.absoluteString,0,0,0,false], .invalid)
reject([source.absoluteString,1,0,0,false], .invalid)
reject([source.absoluteString,0,0,13,false], .invalid)
reject([source.absoluteString,0,0,0,1], .invalid)
reject([source.absoluteString,4096,4096,0,true], .tooLarge)
try Data([0,1,2]).write(to: source)
reject([source.absoluteString,0,0,0,false], .unreadable)
print("Passed iOS rotation, flip, resize, bounds, type, corruption and sandbox checks")
