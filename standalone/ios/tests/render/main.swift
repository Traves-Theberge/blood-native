import UIKit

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
        name.text = "Ada"
        name.sendActions(for: .editingChanged)
        settle()
        precondition(has("Ada") && name.text == "Ada")
        tap("AB+")
        precondition(has("AB+") && !has("Blood type pending"))
        let toggle = descendants(root).compactMap { $0 as? UISwitch }.first!
        precondition(toggle.frame.width > 0 && toggle.superview!.bounds.contains(toggle.frame))
        toggle.isOn = false
        toggle.sendActions(for: .valueChanged)
        precondition(!toggle.isOn)
        tap("Reset")
        precondition(name.text == "" && toggle.isOn && has("Your name"))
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
