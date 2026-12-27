import UIKit

@main
final class App: UIResponder, UIApplicationDelegate {}

final class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        let controller = TourController()
        window.rootViewController = controller
        for context in options.urlContexts { controller.modules.open(context.url) }
        self.window = window
        window.makeKeyAndVisible()
        if let name = ProcessInfo.processInfo.environment["TOUR_PAGE"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if name == "menu" { _ = controller.renderer.tap("Explore demos") }
                else if let url = URL(string: "bloodtour://\(name)") { controller.modules.open(url) }
            }
        }
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        guard let controller = window?.rootViewController as? TourController else { return }
        for context in contexts { controller.modules.open(context.url) }
    }
}

final class TourController: UIViewController {
    let engine = Engine()
    lazy var modules = Modules(engine: engine, root: view)
    lazy var renderer = Renderer(root: view, engine: engine)
    private var started = false
    private var keyboard: CGFloat = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        modules.installServices()
        modules.installAudio()
        modules.installCompose(root: view)
        modules.installImageOps()
        modules.installBiometrics()
        modules.installDeviceServices()
        modules.installPickers(root: view)
        modules.installDatabase()
        modules.installSystem(.live(view))
        _ = renderer
        engine.onChange = { [weak self] in self?.renderer.render() }
        NotificationCenter.default.addObserver(self, selector: #selector(resize), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
    }

    @objc private func resize(_ note: Notification) {
        guard let rect = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        keyboard = view.bounds.intersection(view.convert(rect, from: nil)).height
        engine.update(view, keyboard: keyboard)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.window != nil else { return }
        if !started {
            started = true
            engine.start(view)
        } else {
            engine.update(view, keyboard: keyboard)
        }
    }
}
