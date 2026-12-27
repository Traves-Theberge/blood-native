import CoreLocation
import CoreMotion
import UserNotifications

private func sendJSON(_ value: Any, _ reply: Modules.Reply) {
    guard let data = try? JSONSerialization.data(withJSONObject: value) else {
        return reply(false, 500, "Invalid device data")
    }
    reply(true, 200, String(decoding: data, as: UTF8.self))
}

private func access(_ granted: Bool, undecided: Bool, reply: Modules.Reply) {
    sendJSON(["status": granted ? "granted" : undecided ? "undetermined" : "denied",
              "granted": granted, "canAskAgain": undecided], reply)
}

private final class Fix: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var permission: ((CLAuthorizationStatus) -> Void)?
    private var location: ((CLLocation?, Error?) -> Void)?

    func request(_ done: @escaping (CLAuthorizationStatus) -> Void) -> () -> Void {
        permission = done
        manager.delegate = self
        manager.requestWhenInUseAuthorization()
        return { self.stop() }
    }

    func read(_ done: @escaping (CLLocation?, Error?) -> Void) -> () -> Void {
        location = done
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.requestLocation()
        return { self.stop() }
    }

    private func stop() {
        manager.delegate = nil
        manager.stopUpdatingLocation()
        permission = nil
        location = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if let permission, manager.authorizationStatus != .notDetermined {
            stop()
            permission(manager.authorizationStatus)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let result = location
        stop()
        result?(locations.last, nil)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let result = location
        stop()
        result?(nil, error)
    }
}

struct LocationAccess {
    var status: () -> CLAuthorizationStatus = { CLLocationManager().authorizationStatus }
    var request: (@escaping (CLAuthorizationStatus) -> Void) -> () -> Void = { Fix().request($0) }
    var read: (@escaping (CLLocation?, Error?) -> Void) -> () -> Void = { Fix().read($0) }

    func install(_ modules: Modules) {
        for method in ["permission", "request"] {
            modules.registerCancellable("location", method) { args, reply in
                guard args.isEmpty else { reply(false, 400, "Expected no arguments"); return nil }
                let answer: (CLAuthorizationStatus) -> Void = { value in
                    access(value == .authorizedAlways || value == .authorizedWhenInUse,
                           undecided: value == .notDetermined, reply: reply)
                }
                let value = status()
                if method == "request" && value == .notDetermined { return request(answer) }
                answer(value)
                return nil
            }
        }
        modules.registerCancellable("location", "current") { args, reply in
            guard args.isEmpty else { reply(false, 400, "Expected no arguments"); return nil }
            let value = status()
            guard value == .authorizedAlways || value == .authorizedWhenInUse else {
                reply(false, 403, "Location permission required")
                return nil
            }
            var stop: (() -> Void)?
            let timeout = DispatchWorkItem {
                stop?()
                reply(false, 504, "Location timed out")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
            stop = read { fix, error in
                timeout.cancel()
                guard let fix, fix.horizontalAccuracy >= 0, CLLocationCoordinate2DIsValid(fix.coordinate) else {
                    reply(false, (error as? CLError)?.code == .denied ? 403 : 503, "Location unavailable")
                    return
                }
                sendJSON(["latitude": fix.coordinate.latitude, "longitude": fix.coordinate.longitude,
                          "accuracy": fix.horizontalAccuracy, "timestamp": fix.timestamp.timeIntervalSince1970 * 1000], reply)
            }
            return { timeout.cancel(); stop?() }
        }
    }
}

struct LocalNotices {
    var status: (@escaping (UNAuthorizationStatus) -> Void) -> Void = { done in
        UNUserNotificationCenter.current().getNotificationSettings { done($0.authorizationStatus) }
    }
    var request: (@escaping (Error?) -> Void) -> Void = { done in
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, error in done(error) }
    }
    var add: (UNNotificationRequest, @escaping (Error?) -> Void) -> Void = {
        UNUserNotificationCenter.current().add($0, withCompletionHandler: $1)
    }
    var identifiers: (@escaping ([String]) -> Void) -> Void = { done in
        UNUserNotificationCenter.current().getPendingNotificationRequests { done($0.map(\.identifier)) }
    }
    var remove: ([String]) -> Void = { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: $0) }

    private func granted(_ state: UNAuthorizationStatus) -> Bool {
        state == .authorized || state == .provisional || state == .ephemeral
    }

    func install(_ modules: Modules) {
        let prefix = "blood.native.local."
        for method in ["permission", "request"] {
            modules.register("notifications", method) { args, reply in
                guard args.isEmpty else { return reply(false, 400, "Expected no arguments") }
                let answer: (UNAuthorizationStatus) -> Void = { state in
                    access(granted(state), undecided: state == .notDetermined, reply: reply)
                }
                status { state in
                    guard method == "request", state == .notDetermined else { return answer(state) }
                    request { error in
                        guard error == nil else { return reply(false, 503, "Notification service unavailable") }
                        status(answer)
                    }
                }
            }
        }

        modules.register("notifications", "schedule") { args, reply in
            guard args.count == 4, let id = args[0] as? String, (1...128).contains(id.utf8.count),
                  let title = args[1] as? String, let body = args[2] as? String,
                  let delay = args[3] as? NSNumber, CFGetTypeID(delay) != CFBooleanGetTypeID(),
                  (1...31_536_000).contains(delay.doubleValue), delay.doubleValue.rounded() == delay.doubleValue else {
                return reply(false, 400, "Expected id, title, body and whole seconds")
            }
            status { state in
                guard granted(state) else { return reply(false, 403, "Notification permission required") }
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay.doubleValue, repeats: false)
                add(UNNotificationRequest(identifier: prefix + id, content: content, trigger: trigger)) { error in
                    if error == nil { reply(true, 200, id) }
                    else { reply(false, 503, "Scheduling failed") }
                }
            }
        }
        modules.register("notifications", "cancel") { args, reply in
            guard args.count == 1, let id = args[0] as? String, (1...128).contains(id.utf8.count) else {
                return reply(false, 400, "Expected id")
            }
            remove([prefix + id])
            reply(true, 200, "")
        }
        for method in ["list", "cancelAll"] {
            modules.register("notifications", method) { args, reply in
                guard args.isEmpty else { return reply(false, 400, "Expected no arguments") }
                identifiers { ids in
                    let own = ids.filter { $0.hasPrefix(prefix) }
                    if method == "list" {
                        sendJSON(own.map { String($0.dropFirst(prefix.count)) }.sorted(), reply)
                    } else {
                        if !own.isEmpty { remove(own) }
                        reply(true, 200, "")
                    }
                }
            }
        }
    }
}

extension Modules {
    func installDeviceServices(location: LocationAccess = LocationAccess(), notices: LocalNotices = LocalNotices()) {
        location.install(self)
        notices.install(self)
        for name in ["gyroscope", "magnetometer", "motion"] {
            registerCancellable("sensors", name) { args, reply in
                guard args.isEmpty else { reply(false, 400, "Expected no arguments"); return nil }
                let manager = CMMotionManager()
                let stop = {
                    manager.stopGyroUpdates()
                    manager.stopMagnetometerUpdates()
                    manager.stopDeviceMotionUpdates()
                }
                let timeout = DispatchWorkItem {
                    stop()
                    reply(false, 504, "Sensor timed out")
                }
                let finish: ([String: Double]?) -> Void = { sample in
                    timeout.cancel()
                    stop()
                    if let sample { sendJSON(sample, reply) }
                    else { reply(false, 503, "Sensor unavailable") }
                }
                switch name {
                case "gyroscope" where manager.isGyroAvailable:
                    manager.startGyroUpdates(to: .main) { result, _ in
                        finish(result.map { ["x": $0.rotationRate.x, "y": $0.rotationRate.y, "z": $0.rotationRate.z] })
                    }
                case "magnetometer" where manager.isMagnetometerAvailable:
                    manager.startMagnetometerUpdates(to: .main) { result, _ in
                        finish(result.map { ["x": $0.magneticField.x, "y": $0.magneticField.y, "z": $0.magneticField.z] })
                    }
                case "motion" where manager.isDeviceMotionAvailable:
                    manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { result, _ in
                        finish(result.map { ["roll": $0.attitude.roll, "pitch": $0.attitude.pitch, "yaw": $0.attitude.yaw] })
                    }
                default:
                    reply(false, 503, "Sensor unavailable")
                    return nil
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: timeout)
                return { timeout.cancel(); stop() }
            }
        }
    }
}
