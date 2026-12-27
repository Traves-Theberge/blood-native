import UIKit

final class Node {
    let id: Int
    let kind: String
    var props: [String: Any] = [:]
    var children: [Node] = []
    fileprivate var foreignEvents: [String: Int] = [:]
    fileprivate let foreign: Bool

    init(id: Int, kind: String, foreign: Bool = false) {
        self.id = id
        self.kind = kind
        self.foreign = foreign
    }
}

private extension Array where Element == UInt32 {
    mutating func string(_ value: String) {
        append(UInt32(value.utf8.count))
        var packed: UInt32 = 0
        var shift = 0
        for byte in value.utf8 {
            packed |= UInt32(byte) << shift
            shift += 8
            if shift == 32 {
                append(packed)
                shift = 0
                packed = 0
            }
        }
        if shift != 0 { append(packed) }
    }
}

private final class Output {
    var buffer = [UInt32](repeating: 0, count: 32768)
    var at = 0
    var end = 0
    var names: [Int: String] = [:]

    func word() -> Int {
        precondition(at < end, "Short Blood Native operation")
        defer { at += 1 }
        return Int(buffer[at])
    }

    func number() -> CGFloat { CGFloat(Float(bitPattern: UInt32(word()))) }

    func string() -> String {
        let length = word()
        let start = at * 4
        at += (length + 3) / 4
        precondition(at <= end, "Short Blood Native string")
        return buffer.withUnsafeBytes { String(decoding: $0[start..<(start + length)], as: UTF8.self) }
    }

    func name() -> String { names[word()]! }

    func json() -> Any {
        let raw = string()
        return (try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed)) ?? raw
    }

    func value(_ kind: Int) -> Any? {
        switch kind {
        case 0: return nil
        case 1: return number()
        case 2: return true
        case 3: return false
        case 4, 14, 20, 21: return string()
        case 5, 18: return UInt32(word())
        case 6: return json()
        case 7: return name()
        case 8: return "\(number())%"
        case 9: return "auto"
        case 10:
            let x = number(), y = number(), scale = number(), degrees = number()
            return CGAffineTransform(translationX: x, y: y)
                .rotated(by: degrees * .pi / 180).scaledBy(x: scale, y: scale)
        case 11:
            return ["offsetY": number(), "blurRadius": number(), "color": UInt32(word())] as [String: Any]
        case 12:
            return ["from": UInt32(word()), "to": UInt32(word()), "angle": number()] as [String: Any]
        case 13: return (0..<word()).map { _ in name() }
        case 15: return [UInt32(word())]
        case 16: return UInt32(0)
        case 17: return "currentColor"
        default: preconditionFailure("Unknown Blood Native value \(kind)")
        }
    }

    func props(_ node: Node) {
        for _ in 0..<word() {
            let head = word()
            let id = head & 65535
            let key = names[id]!
            let item = value(head >> 16)
            node.props[key] = item
            if node.foreign && key.hasPrefix("on") {
                node.foreignEvents["top" + key.dropFirst(2)] = item as? Bool == true ? id : nil
            }
        }
    }
}

final class Engine {
    private(set) var roots: [Node] = []
    var onChange: () -> Void = {}
    var onCall: (Int, String, String, Any) -> Void = { _, _, _, _ in }
    var onCancel: (Int) -> Void = { _ in }
    var onCommand: (Int, String, [Any]) -> Void = { _, _, _ in }
    var onMeasure: (Int) -> CGRect? = { _ in nil }
    private var handle = [UInt32](repeating: 0, count: 2)
    private var nodes: [Int: Node] = [:]
    private var listeners: [String: (Int, [[String]])] = [:]
    private var calls = Set<Int>()
    private var timers: [Int: DispatchWorkItem] = [:]
    private var lastFrame: CFTimeInterval = 0
    private var frame: CADisplayLink?
    private var environment: [UInt32] = []
    private var queue: [UInt32] = []
    private let out = Output()
    private var running = false

    init() {
        let result = handle.withUnsafeMutableBytes { bn_open($0.baseAddress!.assumingMemoryBound(to: UInt8.self), $0.count) }
        check(result)
    }

    deinit {
        frame?.invalidate()
        for timer in timers.values { timer.cancel() }
        _ = bn_close(handle[0], handle[1])
    }

    private func check(_ result: UInt32) {
        if result == 0 {
            let reason = blood_last_trap_msg().map { String(cString: $0) } ?? "unknown"
            fatalError("Blood trapped: \(reason)")
        }
    }

    func start(_ view: UIView) {
        if environment.isEmpty { update(view) }
    }

    func update(_ view: UIView, keyboard: CGFloat = 0) {
        let bounds = view.bounds
        guard bounds.width > 0 && bounds.height > 0 else { return }
        let safe = view.safeAreaInsets
        let traits = view.traitCollection
        let fontScale = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).pointSize / 17
        let words: [UInt32] = [
            0, Float(bounds.width).bitPattern, Float(bounds.height).bitPattern,
            Float(traits.displayScale).bitPattern, Float(fontScale).bitPattern,
            traits.userInterfaceStyle == .dark ? 1 : 0,
            Float(safe.top).bitPattern, Float(safe.right).bitPattern,
            Float(safe.bottom).bitPattern, Float(safe.left).bitPattern, Float(keyboard).bitPattern,
            UIAccessibility.isReduceMotionEnabled ? 1 : 0,
            UInt32(ProcessInfo.processInfo.operatingSystemVersion.majorVersion),
            view.effectiveUserInterfaceLayoutDirection == .rightToLeft ? 1 : 0
        ]
        guard environment != words else { return }
        let event: UInt32 = environment.isEmpty ? 1 : 2
        environment = words
        send([event] + words)
    }

    private func field(_ path: [String], _ payload: [String: Any]) -> Any? {
        var value: Any? = payload
        for part in path {
            if let list = value as? [Any] {
                if part == "length" { value = list.count }
                else if let index = Int(part), list.indices.contains(index) { value = list[index] }
                else { return nil }
            } else {
                value = (value as? [String: Any])?[part]
            }
        }
        return value
    }

    func step(_ event: String, _ id: Int, _ payload: [String: Any]) {
        guard let node = nodes[id] else { return }
        if node.foreign {
            if let name = node.foreignEvents[event],
               let data = try? JSONSerialization.data(withJSONObject: payload) {
                var words: [UInt32] = [11, UInt32(name), UInt32(id)]
                words.string(String(decoding: data, as: UTF8.self))
                send(words)
            }
            if !event.hasPrefix("topTouch") { return }
        }
        guard let (name, fields) = listeners[event] else { return }
        var words: [UInt32] = [3, UInt32(name), UInt32(id), UInt32(fields.count)]
        for path in fields {
            switch field(path, payload) {
            case let number as NSNumber:
                words.append(1)
                words.append(number.floatValue.bitPattern)
            case let text as String:
                words.append(2)
                words.string(text)
            default: words.append(0)
            }
        }
        send(words)
    }

    func reply(_ token: Int, _ ok: Bool, _ status: Int, _ body: String, _ more: Bool = false) {
        guard calls.contains(token) else { return }
        if !more { calls.remove(token) }
        var words: [UInt32] = [7, UInt32(token), ok ? 1 : 0, UInt32(truncatingIfNeeded: status)]
        words.string(body)
        send(words)
    }

    private func send(_ event: [UInt32]) {
        queue += event
        guard !running else { return }
        running = true
        defer { running = false }
        while !queue.isEmpty {
            let time = UInt64(Date().timeIntervalSince1970 * 1000)
            let offset = TimeZone.current.secondsFromGMT() / 60
            let input = [UInt32(truncatingIfNeeded: time), UInt32(time >> 32), UInt32(truncatingIfNeeded: offset)] + queue
            queue.removeAll(keepingCapacity: true)
            let lo = handle[0], hi = handle[1]
            var result = input.withUnsafeBytes { source in
                out.buffer.withUnsafeMutableBytes { dest in
                    bn_step(lo, hi, source.baseAddress!.assumingMemoryBound(to: UInt8.self), source.count,
                            dest.baseAddress!.assumingMemoryBound(to: UInt8.self), dest.count)
                }
            }
            check(result)
            if result / 4 > out.buffer.count {
                out.buffer = [UInt32](repeating: 0, count: Int(result) / 2)
                result = out.buffer.withUnsafeMutableBytes {
                    bn_rest(lo, hi, $0.baseAddress!.assumingMemoryBound(to: UInt8.self), $0.count)
                }
                check(result)
            }
            out.at = 0
            out.end = Int(result / 4)
            run()
        }
    }

    private func schedule(_ token: Int, _ ms: CGFloat) {
        timers[token]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.timers[token] = nil
            self?.send([4, UInt32(token)])
        }
        timers[token] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(ms) / 1000, execute: work)
    }

    private final class FrameTarget {
        weak var engine: Engine?
        @objc func tick() { engine?.tick() }
    }

    private func tick() {
        frame?.isPaused = true
        let now = CACurrentMediaTime()
        let elapsed = min(64, (now - lastFrame) * 1000)
        lastFrame = now
        send([5, Float(elapsed).bitPattern])
    }

    private func requestFrame() {
        if frame == nil {
            let target = FrameTarget()
            target.engine = self
            frame = CADisplayLink(target: target, selector: #selector(FrameTarget.tick))
            frame?.add(to: .main, forMode: .common)
        }
        let now = CACurrentMediaTime()
        if now - lastFrame > 0.064 { lastFrame = now }
        frame?.isPaused = false
    }

    private func children() -> [Node] {
        (0..<out.word()).map { _ in nodes[out.word()]! }
    }

    private func run() {
        var animation: (Double, Int)?
        while out.at < out.end {
            let op = out.word() & 255
            switch op {
            case 1:
                let base = out.word()
                for (index, name) in out.string().components(separatedBy: "\n").enumerated() {
                    out.names[base + index] = name
                }
            case 2, 19:
                let node = Node(id: out.word(), kind: out.name(), foreign: op == 19)
                out.props(node)
                node.children = children()
                nodes[node.id] = node
            case 3, 4, 5:
                let node = nodes[out.word()]!
                if op != 4 { out.props(node) }
                if op != 3 { node.children = children() }
            case 6:
                roots = [nodes[out.word()]!]
                if let (duration, flags) = animation, !UIAccessibility.isReduceMotionEnabled {
                    UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: flags & 1 == 1 ? 0.7 : 1,
                                   initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: onChange)
                    animation = nil
                } else { onChange() }
            case 7: nodes[out.word()] = nil
            case 8:
                let name = out.word()
                let paths = out.string().split(separator: " ").map { $0.components(separatedBy: ".") }
                listeners[out.names[name]!] = (name, paths)
            case 9, 20:
                let id = out.word()
                let name = op == 9 ? out.name() : out.string()
                onCommand(id, name, out.json() as? [Any] ?? [])
            case 10: schedule(out.word(), out.number())
            case 11: timers.removeValue(forKey: out.word())?.cancel()
            case 12: requestFrame()
            case 13: animation = (Double(out.number()) / 1000, out.word())
            case 14, 23:
                let token = out.word()
                if token != 0 { calls.insert(token) }
                onCall(token, out.string(), out.string(), out.json())
            case 15:
                let token = out.word()
                calls.remove(token)
                onCancel(token)
            case 16:
                let id = out.word()
                if let rect = onMeasure(id) {
                    send([6, UInt32(id)] + [rect.minX, rect.minY, rect.width, rect.height].map { Float($0).bitPattern })
                }
            case 17: _ = out.word()
            default: preconditionFailure("Unknown Blood Native operation \(op)")
            }
        }
    }
}
