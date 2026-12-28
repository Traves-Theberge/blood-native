import UIKit

func tourPath(_ source: String) -> UIBezierPath? {
    let scanner = Scanner(string: source)
    scanner.locale = Locale(identifier: "en_US_POSIX")
    scanner.charactersToBeSkipped = .whitespacesAndNewlines.union(CharacterSet(charactersIn: ","))
    let path = UIBezierPath()
    var command = ""
    var control: CGPoint?
    func number() -> CGFloat? {
        guard let x = scanner.scanDouble(), x.isFinite else { return nil }
        return CGFloat(x)
    }
    while !scanner.isAtEnd {
        let mark = scanner.currentIndex
        if let letter = scanner.scanCharacter(), letter.isLetter {
            command = String(letter)
        } else {
            scanner.currentIndex = mark
        }
        let start: CGPoint = path.isEmpty ? .zero : path.currentPoint
        let origin = command.lowercased() == command ? start : .zero
        func point() -> CGPoint? {
            guard let x = number(), let y = number() else { return nil }
            return CGPoint(x: x + origin.x, y: y + origin.y)
        }
        let previous = control ?? start
        control = nil
        switch command.uppercased() {
        case "M":
            guard let p = point() else { return nil }
            path.move(to: p)
            command = command == "m" ? "l" : "L"
        case "H":
            guard let x = number() else { return nil }
            path.addLine(to: CGPoint(x: x + origin.x, y: start.y))
        case "V":
            guard let y = number() else { return nil }
            path.addLine(to: CGPoint(x: start.x, y: y + origin.y))
        case "L":
            guard let p = point() else { return nil }
            path.addLine(to: p)
        case "C", "S":
            let reflected = CGPoint(x: 2 * start.x - previous.x, y: 2 * start.y - previous.y)
            guard let first = command.uppercased() == "S" ? reflected : point(),
                  let second = point(), let p = point() else { return nil }
            path.addCurve(to: p, controlPoint1: first, controlPoint2: second)
            control = second
        case "A":
            guard let rx = number(), let ry = number(), rx == ry,
                  number() != nil, let large = number(), let sweep = number(), let end = point() else { return nil }
            let dx = end.x - start.x, dy = end.y - start.y
            let chord = hypot(dx, dy)
            if chord == 0 { continue }
            if rx == 0 {
                path.addLine(to: end)
                continue
            }
            let radius = max(abs(rx), chord / 2)
            let offset = sqrt(max(0, radius * radius - chord * chord / 4)) / chord * (large == sweep ? -1 : 1)
            let center = CGPoint(x: (start.x + end.x) / 2 - dy * offset, y: (start.y + end.y) / 2 + dx * offset)
            path.addArc(withCenter: center, radius: radius,
                        startAngle: atan2(start.y - center.y, start.x - center.x),
                        endAngle: atan2(end.y - center.y, end.x - center.x), clockwise: sweep != 0)
        case "Z":
            path.close()
            command = ""
        default: return nil
        }
    }
    return path
}

final class VectorView: UIView {
    private var root: Node?

    func configure(_ node: Node) {
        root = node
        isOpaque = false
        contentMode = .redraw
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let root, let context = UIGraphicsGetCurrentContext(),
              let width = root.props["vbWidth"] as? CGFloat, width > 0,
              let height = root.props["vbHeight"] as? CGFloat, height > 0 else { return }
        let scale = min(bounds.width / width, bounds.height / height)
        context.translateBy(x: (bounds.width - width * scale) / 2, y: (bounds.height - height * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -(root.props["minX"] as? CGFloat ?? 0), y: -(root.props["minY"] as? CGFloat ?? 0))
        for child in root.children { drawShape(child) }
    }

    private func drawShape(_ node: Node) {
        func number(_ key: String, _ fallback: CGFloat = 0) -> CGFloat { node.props[key] as? CGFloat ?? fallback }
        func paint(_ key: String) -> UIColor? {
            guard let argb = node.props[key] as? UInt32, argb != 0 else { return nil }
            func part(_ shift: Int) -> CGFloat { CGFloat(argb >> shift & 255) / 255 }
            return UIColor(red: part(16), green: part(8), blue: part(0), alpha: part(24) * number(key + "Opacity", 1))
        }
        let path: UIBezierPath
        switch node.kind {
        case "RNSVGRect":
            let rect = CGRect(x: number("x"), y: number("y"), width: number("width"), height: number("height"))
            path = UIBezierPath(roundedRect: rect, byRoundingCorners: .allCorners,
                                cornerRadii: CGSize(width: number("rx"), height: number("ry")))
        case "RNSVGPath":
            guard let data = node.props["d"] as? String, let shape = tourPath(data) else { return }
            path = shape
        default: return
        }
        if let fill = paint("fill") {
            fill.setFill()
            path.fill()
        }
        if let stroke = paint("stroke") {
            path.lineWidth = number("strokeWidth", 1)
            path.lineCapStyle = CGLineCap(rawValue: Int32(number("strokeLinecap"))) ?? .butt
            path.lineJoinStyle = CGLineJoin(rawValue: Int32(number("strokeLinejoin"))) ?? .miter
            stroke.setStroke()
            path.stroke()
        }
    }
}
