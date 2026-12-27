import UIKit

final class LiquidView: UIView {
    private let samples = 120
    private var field = [Float](repeating: 0, count: 240)
    private var finger: CGPoint?
    private var clock: CADisplayLink?
    private var baseline: CGFloat { bounds.midY }
    private let paint = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [UIColor(red: 1, green: 0.17, blue: 0.25, alpha: 1).cgColor,
                 UIColor(red: 0.57, green: 0, blue: 0.08, alpha: 1).cgColor,
                 UIColor(red: 0.08, green: 0, blue: 0.02, alpha: 1).cgColor] as CFArray, locations: nil)!

    override func didMoveToWindow() {
        clock?.invalidate()
        clock = nil
        guard window != nil else { return }
        isOpaque = false
        for i in 0..<samples { field[i] = 65 * cos(Float(i) * .pi / Float(samples - 1)) }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFramesPerSecond = 60
        link.add(to: .main, forMode: .common)
        clock = link
    }

    @objc private func tick() {
        let x = finger.map { Float($0.x / max(1, bounds.width)) * Float(samples - 1) } ?? -1
        let pull = Float((finger?.y ?? baseline) - baseline)
        field.withUnsafeMutableBufferPointer { buffer in
            bn_wave(buffer.baseAddress, buffer.count, x, pull)
            bn_wave(buffer.baseAddress, buffer.count, x, pull)
        }
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: bounds.height))
        for i in 0..<samples {
            path.addLine(to: CGPoint(x: bounds.width * CGFloat(i) / CGFloat(samples - 1), y: baseline + CGFloat(field[i])))
        }
        path.addLine(to: CGPoint(x: bounds.width, y: bounds.height))
        ctx.saveGState()
        path.addClip()
        ctx.drawLinearGradient(paint, start: CGPoint(x: 0, y: baseline - 40), end: CGPoint(x: 0, y: bounds.height), options: .drawsBeforeStartLocation)
        ctx.restoreGState()
        UIColor.systemPink.setStroke()
        path.lineWidth = 3
        path.stroke()
        let hint = "TOUCH AND DRAG THE SURFACE" as NSString
        let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .medium)
        hint.draw(at: CGPoint(x: bounds.midX - hint.size(withAttributes: [.font:font]).width / 2, y: 42),
                  withAttributes: [.font:font, .foregroundColor:UIColor.white])
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        finger = touches.first?.location(in: self)
        if let point = finger {
            let index = Int(point.x / max(bounds.width, 1) * CGFloat(samples))
            field[samples + min(samples - 1, max(0, index))] += 90
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { finger = touches.first?.location(in: self) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finger = nil }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finger = nil }
}
