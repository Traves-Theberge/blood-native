import UIKit
import CoreLocation
import UserNotifications

final class Engine {
    var onCall: (Int, String, String, Any) -> Void = { _, _, _, _ in }
    var onCancel: (Int) -> Void = { _ in }
    var replies: [Int: (Int, String)] = [:]

    func reply(_ token: Int, _ ok: Bool, _ status: Int, _ body: String, _ more: Bool = false) {
        precondition(replies[token] == nil && ok == (status == 200))
        replies[token] = (status, body)
    }
}

let engine = Engine()
let view = UIView()
let modules = Modules(engine: engine, root: view)
var token = 0
@discardableResult
func call(_ module: String, _ method: String, _ args: [Any] = [], _ expected: Int = 200) -> String {
    token += 1
    engine.onCall(token, module, method, args)
    let deadline = Date(timeIntervalSinceNow: 2)
    while Date() < deadline && engine.replies[token] == nil {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
    }
    guard let (status, body) = engine.replies[token] else { fatalError("Missing \(method) reply") }
    precondition(status == expected, "\(module).\(method) returned \(status)")
    return body
}

func object(_ text: String) -> [String: Any] {
    try! JSONSerialization.jsonObject(with: Data(text.utf8)) as! [String: Any]
}

var requests = 0
var status: UNAuthorizationStatus = .notDetermined
var pending: [String: UNNotificationRequest] = [:]
var notices = LocalNotices()
notices.status = { $0(status) }
notices.request = { done in requests += 1; status = .authorized; done(nil) }
notices.add = { request, done in pending[request.identifier] = request; done(nil) }
notices.identifiers = { $0(Array(pending.keys)) }
notices.remove = { ids in for id in ids { pending[id] = nil } }
var location = LocationAccess()
var permission: CLAuthorizationStatus = .notDetermined
location.status = { permission }
location.request = { reply in requests += 1; permission = .denied; reply(permission); return {} }
var stops = 0
location.read = { done in
    done(CLLocation(latitude: 37, longitude: -121), nil)
    return { stops += 1 }
}
modules.installDeviceServices(location: location, notices: notices)
precondition(object(call("location", "permission"))["canAskAgain"] as? Bool == true)
call("location", "current", [], 403)
call("location", "request", [1], 400)
call("notifications", "request", [1], 400)
precondition(requests == 0)
precondition(object(call("location", "request"))["status"] as? String == "denied")
call("location", "request")
precondition(requests == 1)
permission = .authorizedWhenInUse
precondition(object(call("location", "current"))["latitude"] as? Double == 37)
location.read = { _ in { stops += 1 } }
modules.installDeviceServices(location: location, notices: notices)
engine.onCall(999, "location", "current", [])
engine.onCancel(999)
precondition(stops == 1 && engine.replies[999] == nil)
precondition(object(call("notifications", "permission"))["status"] as? String == "undetermined")
let args: [Any] = ["example", "Test", "Body", 61]
call("notifications", "schedule", args, 403)
precondition(requests == 1 && pending.isEmpty)
precondition(object(call("notifications", "request"))["granted"] as? Bool == true)
call("notifications", "request")
precondition(requests == 2)
for invalid in [0, -1, 0.5, true, 31536001] as [Any] {
    call("notifications", "schedule", ["test", "title", "body", invalid], 400)
}
precondition(call("notifications", "schedule", args) == "example")
let item = pending.values.first!
precondition((item.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval == 61)
precondition(item.content.title == "Test" && item.content.body == "Body")
pending["unrelated"] = item
precondition(call("notifications", "list") == #"["example"]"#)
call("notifications", "cancel", ["example"])
precondition(call("notifications", "list") == "[]")
call("notifications", "schedule", args)
call("notifications", "cancelAll")
precondition(Array(pending.keys) == ["unrelated"])
for key in ["gyroscope", "magnetometer", "motion"] {
    call("sensors", key, [], 503)
}
print("Passed injected location, local notification and simulator motion checks")
