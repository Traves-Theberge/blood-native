import UIKit
import AVFoundation

func settle() {
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
}

func descendants(_ view: UIView) -> [UIView] {
    [view] + view.subviews.flatMap(descendants)
}

let root = UIView(frame: CGRect(x: 0, y: 0, width: 430, height: 932))
let engine = Engine()
let modules = Modules(engine: engine, root: root)
let renderer = Renderer(root: root, engine: engine)
engine.onChange = { renderer.render() }
if let font = Bundle.main.url(forResource: "Anton", withExtension: "ttf") {
    CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil)
}
engine.start(root)
settle()

func nodes(_ roots: [Node]) -> [Node] {
    roots.flatMap { [$0] + nodes($0.children) }
}

func button(_ title: String) -> UIButton? {
    descendants(root).compactMap { $0 as? UIButton }.last { $0.accessibilityLabel == title }
}

func has(_ text: String) -> Bool {
    descendants(root).contains { ($0 as? UILabel)?.text == text && $0.bounds.width > 0 && $0.bounds.height > 0 }
}

func tap(_ title: String) {
    precondition(has(title), "Missing \(title)")
    precondition(renderer.tap(title))
    settle()
}

func dismiss(_ title: String) {
    guard let control = button(title) else { fatalError("Missing \(title)") }
    control.sendActions(for: .primaryActionTriggered)
    settle()
}

precondition(tourPath("M0 0L10 0L10 10ZM20 20l5 0")?.currentPoint == CGPoint(x: 25, y: 20))
precondition(tourPath("M0,0 5,0 5,5Z")?.bounds.size == CGSize(width: 5, height: 5))
precondition(tourPath("M0 0Z5 5") == nil)
let film = FilmView()
let layer = film.layer as! AVPlayerLayer
let source = #"[0,[{"uri":"file:///tmp/fixture.mp4"}]]"#
for replacement: [String: Any] in [[:], ["player": NSNull()], ["player": "invalid"]] {
    film.configure(props: ["player": source]) { _, _ in }
    precondition(layer.player != nil)
    film.configure(props: replacement) { _, _ in }
    precondition(layer.player == nil)
}

func checkCoverOverlay() {
    let hero = BNNodeNew()!
    defer { BNNodeFreeRecursive(hero) }
    BNNodeStyleSetAlignItems(hero, .center)
    BNNodeStyleSetJustifyContent(hero, .center)
    let film = BNNodeNew()!
    let drip = BNNodeNew()!
    for (index, layer) in [film, drip].enumerated() {
        BNNodeStyleSetWidth(layer, 320)
        BNNodeStyleSetHeight(layer, 180)
        BNNodeInsertChild(hero, layer, index)
    }
    BNNodeStyleSetPositionType(drip, .absolute)
    BNNodeCalculateLayout(hero, 400, 700, .LTR)
    for layer in [film, drip] {
        precondition(BNNodeLayoutGetLeft(layer) == 40 && BNNodeLayoutGetTop(layer) == 260, "Cover layers should overlap")
    }
    BNNodeStyleSetPosition(drip, .top, 10)
    BNNodeCalculateLayout(hero, 400, 700, .LTR)
    precondition(BNNodeLayoutGetTop(drip) == 10 && BNNodeLayoutGetTop(film) == 260)
}

checkCoverOverlay()
tap("Explore demos")
let pages = ["LIQUID", "PULSE", "CARDS", "SPRINGS", "CONTROLS", "SHEETS", "TABS", "SCREENS", "HAPTICS", "LISTS", "FEED", "STYLE", "EVENTS", "VIDEO", "CAMERA", "PLACES"]
for title in pages {
    precondition(button("Back") == nil)
    tap(title)
    precondition(button("Back") != nil, "Could not open \(title)")
    switch title {
    case "LIQUID": precondition(descendants(root).contains { $0 is LiquidView })
    case "PULSE":
        tap("Morph")
        precondition(has("IRIS"))
    case "SPRINGS": tap("Jump")
    case "CONTROLS":
        let name = descendants(root).compactMap { $0 as? UITextField }.first!
        let field = nodes(engine.roots).first { $0.kind == "TextInput" }!
        for (mode, expected) in [("none", UITextAutocapitalizationType.none), ("characters", .allCharacters), ("sentences", .sentences), ("words", .words)] {
            field.props["autoCapitalize"] = mode
            renderer.render()
            precondition(name.autocapitalizationType == expected)
        }
        let label = descendants(root).compactMap { $0 as? UILabel }.first { $0.text == "Your name" }!
        let paragraph = nodes(engine.roots).first { label.accessibilityIdentifier == "bn-\($0.id)" }!
        let saved = paragraph.props
        paragraph.props["lineHeight"] = 50
        renderer.render()
        let style = label.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        precondition(style?.minimumLineHeight == 50 && style?.maximumLineHeight == 50)
        precondition(abs(label.bounds.height - 50) < 1)
        for limit in [2, 1, 0] {
            paragraph.props["numberOfLines"] = limit
            renderer.render()
            let mode = label.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
            precondition(mode?.lineBreakMode == (limit > 0 ? .byTruncatingTail : .byWordWrapping))
        }
        paragraph.props = saved
        renderer.render()
        name.text = "Ada"
        name.sendActions(for: .editingChanged)
        settle()
        precondition(has("Ada") && name.text == "Ada")
        tap("AB+")
        let badge = descendants(root).compactMap { $0 as? UILabel }.first { $0.text == "Ada" }!.superview!
        func badgeHas(_ text: String) -> Bool {
            badge.subviews.contains { ($0 as? UILabel)?.text == text }
        }
        precondition(badgeHas("AB+") && !has("Blood type pending"))
        let toggle = descendants(root).compactMap { $0 as? UISwitch }.first!
        precondition(toggle.frame.width > 0 && toggle.superview!.bounds.contains(toggle.frame))
        toggle.isOn = false
        toggle.sendActions(for: .valueChanged)
        settle()
        precondition(!toggle.isOn && !badgeHas("AB+") && has("AB+"))
        tap("Reset")
        precondition(name.text == "" && toggle.isOn && has("Your name") && badgeHas("Blood type pending"))
    case "SHEETS":
        tap("Open the sheet")
        precondition(has("Hello"))
        dismiss("Close")
        precondition(!has("Hello"))
    case "TABS":
        tap("Add one")
        precondition(has("1"))
        let bar = descendants(root).compactMap { $0 as? UITabBar }.first!
        bar.delegate?.tabBar?(bar, didSelect: bar.items![1])
        settle()
        precondition(!has("Add one"))
    case "SCREENS":
        let back = button("Back")!.superview!
        let screen = nodes(engine.roots).first { back.accessibilityIdentifier == "bn-\($0.id)" }!
        let header = screen.children.first { $0.kind == "RNSScreenStackHeaderConfig" }!
        let saved = header.props
        header.props["hidden"] = true
        renderer.render()
        precondition(button("Back") == nil && !(back.gestureRecognizers ?? []).contains { $0 is UIScreenEdgePanGestureRecognizer })
        header.props = saved
        renderer.render()
        precondition(button("Back") != nil && (back.gestureRecognizers ?? []).filter { $0 is UIScreenEdgePanGestureRecognizer }.count == 1)
        tap("Deeper")
        precondition(has("2"))
        dismiss("Back")
        precondition(!has("2"))
    case "HAPTICS": tap("LIGHT")
    case "LISTS":
        tap("ROW 5000")
        precondition(has("5000"))
    case "FEED": precondition(has("1"))
    case "STYLE": tap("Next")
    case "PLACES": precondition(has("Drag the map. Tap a drop."))
    case "VIDEO": precondition(descendants(root).contains { $0 is FilmView })
    default: break
    }
    dismiss("Back")
    precondition(button("Back") == nil, "Could not close \(title)")
    print("Passed \(title)")
}
