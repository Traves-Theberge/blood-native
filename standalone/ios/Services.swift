import UIKit
import AVFoundation
import Network
import CoreMotion
import CryptoKit

private func respond(_ finish: Modules.Reply, _ value: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: value) else {
        finish(false, 500, "Invalid device response")
        return
    }
    finish(true, 200, String(decoding: data, as: UTF8.self))
}

extension Modules {
    func installServices(session: URLSession = .shared) {
        register("crypto", "randomUUID") { args, finish in
            guard args.isEmpty else { return finish(false, 400, "Expected no arguments") }
            finish(true, 200, UUID().uuidString.lowercased())
        }
        register("crypto", "digest") { args, finish in
            guard args.count == 2, let algorithm = args[0] as? String, let text = args[1] as? String else {
                return finish(false, 400, "Expected algorithm and text")
            }
            let input = Data(text.utf8)
            let bytes: [UInt8]
            switch algorithm {
            case "SHA256", "SHA-256": bytes = Array(SHA256.hash(data: input))
            case "SHA384", "SHA-384": bytes = Array(SHA384.hash(data: input))
            case "SHA512", "SHA-512": bytes = Array(SHA512.hash(data: input))
            default: return finish(false, 400, "Unsupported digest")
            }
            finish(true, 200, bytes.map { String(format: "%02x", $0) }.joined())
        }
        registerCancellable("http", "fetch") { args, finish in
            guard let text = args.first as? String, let url = URL(string: text),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else {
                finish(false, 0, "Expected HTTP or HTTPS URL")
                return nil
            }
            let options = args.dropFirst().first as? [String: Any] ?? [:]
            var req = URLRequest(url: url)
            req.httpMethod = options["method"] as? String ?? "GET"
            req.allHTTPHeaderFields = options["headers"] as? [String: String]
            req.httpBody = (options["body"] as? String).map { Data($0.utf8) }
            let task = session.dataTask(with: req) { data, response, error in
                guard error == nil, let response = response as? HTTPURLResponse else {
                    finish(false, 0, error?.localizedDescription ?? "Missing HTTP response")
                    return
                }
                let code = response.statusCode
                finish((200..<300).contains(code), code, String(decoding: data ?? Data(), as: UTF8.self))
            }
            task.resume()
            return { task.cancel() }
        }

        register("device", "info") { _, finish in
            let d = UIDevice.current
            respond(finish, ["model": d.model, "system": d.systemName, "version": d.systemVersion,
                             "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled])
        }
        register("battery", "state") { _, finish in
            let d = UIDevice.current
            let monitoring = d.isBatteryMonitoringEnabled
            d.isBatteryMonitoringEnabled = true
            defer { d.isBatteryMonitoringEnabled = monitoring }
            guard d.batteryLevel >= 0 else { finish(false, 503, "No battery information"); return }
            respond(finish, ["level": d.batteryLevel, "charging": d.batteryState == .charging])
        }
        register("locale", "current") { _, finish in
            respond(finish, ["locale": Locale.current.identifier, "languages": Locale.preferredLanguages,
                             "timeZone": TimeZone.current.identifier])
        }
        register("accessibility", "state") { _, finish in
            respond(finish, ["voiceOver": UIAccessibility.isVoiceOverRunning,
                             "reduceMotion": UIAccessibility.isReduceMotionEnabled,
                             "boldText": UIAccessibility.isBoldTextEnabled])
        }
        registerCancellable("network", "state") { _, finish in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak monitor] path in
                monitor?.cancel()
                respond(finish, ["connected": path.status == .satisfied, "expensive": path.isExpensive,
                                 "wifi": path.usesInterfaceType(.wifi), "cellular": path.usesInterfaceType(.cellular)])
            }
            monitor.start(queue: .main)
            return { monitor.cancel() }
        }
        registerCancellable("sensors", "acceleration") { _, finish in
            let motion = CMMotionManager()
            guard motion.isAccelerometerAvailable else {
                finish(false, 503, "No accelerometer")
                return nil
            }
            let timeout = DispatchWorkItem { [weak motion] in
                motion?.stopAccelerometerUpdates()
                finish(false, 504, "Accelerometer timeout")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: timeout)
            motion.startAccelerometerUpdates(to: .main) { [weak motion] data, _ in
                timeout.cancel()
                motion?.stopAccelerometerUpdates()
                guard let v = data?.acceleration else { finish(false, 503, "No acceleration data"); return }
                respond(finish, ["x": v.x, "y": v.y, "z": v.z])
            }
            return {
                timeout.cancel()
                motion.stopAccelerometerUpdates()
            }
        }
    }
}

struct DisplayState {
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let brightness: CGFloat
}

struct NativeSystem {
    let display: () -> DisplayState?
    let awake: (Bool) -> Void
    let speak: (String) -> Void
    let stop: () -> Void

    static func live(_ view: UIView) -> NativeSystem {
        let speaker = AVSpeechSynthesizer()
        return NativeSystem(display: { [weak view] in
            guard let screen = view?.window?.windowScene?.screen else { return nil }
            return DisplayState(width: screen.bounds.width, height: screen.bounds.height,
                                scale: screen.scale, brightness: screen.brightness)
        }, awake: { UIApplication.shared.isIdleTimerDisabled = $0 },
           speak: { speaker.speak(AVSpeechUtterance(string: $0)) },
           stop: { speaker.stopSpeaking(at: .immediate) })
    }
}

extension Modules {
    func installSystem(_ system: NativeSystem) {
        register("app", "info") { _, finish in
            let app = Bundle.main
            let info = app.infoDictionary ?? [:]
            respond(finish, ["identifier": app.bundleIdentifier ?? "",
                             "name": (info["CFBundleDisplayName"] ?? info["CFBundleName"]) as? String ?? "",
                             "version": info["CFBundleShortVersionString"] as? String ?? "",
                             "build": info["CFBundleVersion"] as? String ?? ""])
        }
        register("screen", "info") { _, finish in
            guard let screen = system.display() else { return finish(false, 503, "No display") }
            respond(finish, ["width": screen.width, "height": screen.height, "scale": screen.scale])
        }
        register("screen", "brightness") { _, finish in
            guard let screen = system.display() else { return finish(false, 503, "No display") }
            finish(true, 200, String(Double(screen.brightness)))
        }
        register("screen", "keepAwake") { args, finish in
            guard args.count == 1, let value = args.first as? NSNumber,
                  CFGetTypeID(value) == CFBooleanGetTypeID() else { return finish(false, 400, "Expected a boolean") }
            system.awake(value.boolValue)
            finish(true, 200, "")
        }
        register("speech", "speak") { args, finish in
            guard args.count == 1, let text = args.first as? String,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return finish(false, 400, "Expected text to speak")
            }
            system.speak(text)
            finish(true, 200, "")
        }
        register("speech", "stop") { _, finish in
            system.stop()
            finish(true, 200, "")
        }
    }
}
