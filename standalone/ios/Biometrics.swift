import UIKit
import LocalAuthentication

enum BiometricResult: String {
    case ok, unavailable, notEnrolled, locked, cancelled, failed

    static func failure(_ error: Error?, fallback: BiometricResult) -> BiometricResult {
        guard let error = error as? LAError else { return fallback }
        switch error.code {
        case .biometryNotAvailable, .passcodeNotSet, .notInteractive: return .unavailable
        case .biometryNotEnrolled: return .notEnrolled
        case .biometryLockout: return .locked
        case .appCancel, .systemCancel, .userCancel, .userFallback: return .cancelled
        default: return fallback
        }
    }

    func send(_ key: String, _ reply: Modules.Reply) {
        let value: [String: Any] = [key: self == .ok, "reason": rawValue]
        let body = try! JSONSerialization.data(withJSONObject: value)
        reply(true, 200, String(decoding: body, as: UTF8.self))
    }
}

protocol BiometricSession: AnyObject {
    func status() -> BiometricResult
    func verify(_ reason: String, _ done: @escaping (BiometricResult) -> Void)
    func invalidate()
}

private final class LocalSession: BiometricSession {
    let context = LAContext()

    func status() -> BiometricResult {
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) { return .ok }
        return .failure(error, fallback: .unavailable)
    }

    func verify(_ reason: String, _ done: @escaping (BiometricResult) -> Void) {
        context.localizedFallbackTitle = ""
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, error in
            let result: BiometricResult = success ? .ok : .failure(error, fallback: .failed)
            DispatchQueue.main.async { done(result) }
        }
    }

    func invalidate() { context.invalidate() }
}

private final class Biometrics {
    private var pending: (id: UUID, session: BiometricSession, reply: Modules.Reply)?
    private var observers: [NSObjectProtocol] = []
    private var background = false

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.background = true
            self?.cancel(report: true)
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.background = false
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        cancel(report: false)
    }

    private func cancel(report: Bool) {
        guard let current = pending else { return }
        pending = nil
        current.session.invalidate()
        if report { BiometricResult.cancelled.send("authenticated", current.reply) }
    }

    func authenticate(_ args: [Any], _ make: () -> BiometricSession, _ reply: @escaping Modules.Reply) -> (() -> Void)? {
        guard args.count == 1, let message = args.first as? String,
              !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            reply(false, 400, "Expected a reason")
            return nil
        }
        guard pending == nil else {
            reply(false, 409, "Authentication already in progress")
            return nil
        }
        guard !background else {
            reply(false, 409, "Cannot authenticate in background")
            return nil
        }
        let session = make()
        let state = session.status()
        guard state == .ok else {
            state.send("authenticated", reply)
            return nil
        }
        let id = UUID()
        pending = (id, session, reply)
        session.verify(message) { [weak self] result in
            guard let self, let current = self.pending, current.id == id else { return }
            self.pending = nil
            result.send("authenticated", current.reply)
        }
        return { [weak self] in
            if self?.pending?.id == id { self?.cancel(report: false) }
        }
    }
}

extension Modules {
    func installBiometrics(_ make: @escaping () -> BiometricSession = { LocalSession() }) {
        let biometrics = Biometrics()
        register("biometrics", "status") { args, reply in
            guard args.isEmpty else { return reply(false, 400, "Expected no arguments") }
            make().status().send("available", reply)
        }
        registerCancellable("biometrics", "authenticate") { args, reply in
            biometrics.authenticate(args, make, reply)
        }
    }
}
