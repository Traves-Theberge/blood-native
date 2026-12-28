import Foundation

enum ComposeDraft {
    case mail(String, String, String)
    case sms(String, String)
    case event(String, Date, Date, String, String)
    case web(URL)
    case document(String, String)

    private static func validHost(_ host: String) -> Bool {
        if host.contains(":") {
            let literal = host.hasPrefix("[") && host.hasSuffix("]") ? String(host.dropFirst().dropLast()) : host
            var address = in6_addr()
            return inet_pton(AF_INET6, literal, &address) == 1
        }
        return host.range(of: #"\A[A-Za-z0-9.-]+\z"#, options: .regularExpression) != nil
    }

    init?(_ operation: String, _ args: [Any]) {
        func text(_ index: Int, _ limit: Int, multiline: Bool = false) -> String? {
            guard let value = args[index] as? String, value.utf16.count <= limit,
                  !value.contains("\0"), multiline || value.rangeOfCharacter(from: .newlines) == nil else { return nil }
            return value
        }

        func date(_ index: Int) -> Date? {
            guard let n = args[index] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                  let ms = Int64(exactly: n.doubleValue), (0...253402300799999).contains(ms) else { return nil }
            return Date(timeIntervalSince1970: Double(ms) / 1000)
        }

        switch (operation, args.count) {
        case ("mail.compose", 3):
            guard let address = text(0, 254),
                  address.range(of: #"\A[A-Za-z0-9_+-]+(?:\.[A-Za-z0-9_+-]+)*@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+\z"#, options: .regularExpression) != nil,
                  let subject = text(1, 256), let body = text(2, 16384, multiline: true) else { return nil }
            self = .mail(address, subject, body)
        case ("sms.compose", 2):
            guard let number = text(0, 16),
                  number.range(of: #"\A\+?[0-9]{3,15}\z"#, options: .regularExpression) != nil,
                  let body = text(1, 4096, multiline: true) else { return nil }
            self = .sms(number, body)
        case ("calendar.compose", 5):
            guard let title = text(0, 256), !title.trimmingCharacters(in: .whitespaces).isEmpty,
                  let start = date(1), let end = date(2), start < end, let place = text(3, 512),
                  let notes = text(4, 16384, multiline: true) else { return nil }
            self = .event(title, start, end, place, notes)
        case ("print.text", 2):
            guard let title = text(0, 128), !title.trimmingCharacters(in: .whitespaces).isEmpty,
                  let body = text(1, 16384, multiline: true),
                  !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            self = .document(title, body)
        case ("browser.open", 1):
            guard let raw = text(0, 4096), raw.hasPrefix("https://"),
                  let url = URL(string: raw, encodingInvalidCharacters: false),
                  let host = url.host(percentEncoded: true), !host.isEmpty,
                  Self.validHost(host),
                  url.user == nil, url.password == nil,
                  url.port == nil || (1...65535).contains(url.port!) else { return nil }
            self = .web(url)
        default: return nil
        }
    }
}

#if canImport(UIKit)
import UIKit
import MessageUI
import SafariServices
import EventKitUI

private final class Compose: NSObject, MFMailComposeViewControllerDelegate, MFMessageComposeViewControllerDelegate, EKEventEditViewDelegate {
    weak var root: UIView?
    private var printing = false

    func show(_ operation: String, _ args: [Any], _ reply: @escaping Modules.Reply) {
        guard let draft = ComposeDraft(operation, args) else { return reply(false, 400, "Invalid draft") }
        guard !printing, let root, let window = root.window, window.windowScene?.activationState == .foregroundActive,
              let parent = window.rootViewController, parent.presentedViewController == nil else {
            return reply(false, 409, "Cannot present now")
        }
        let controller: UIViewController
        switch draft {
        case .mail(let recipient, let subject, let body):
            guard MFMailComposeViewController.canSendMail() else { return reply(false, 503, "Mail unavailable") }
            let mail = MFMailComposeViewController()
            mail.mailComposeDelegate = self
            mail.setToRecipients([recipient])
            mail.setSubject(subject)
            mail.setMessageBody(body, isHTML: false)
            controller = mail
        case .sms(let number, let body):
            guard MFMessageComposeViewController.canSendText() else { return reply(false, 503, "Messages unavailable") }
            let sms = MFMessageComposeViewController()
            sms.messageComposeDelegate = self
            sms.recipients = [number]
            sms.body = body
            controller = sms
        case .event(let title, let start, let end, let place, let notes):
            let editor = EKEventEditViewController()
            let store = EKEventStore()
            let event = EKEvent(eventStore: store)
            event.title = title
            event.startDate = start
            event.endDate = end
            event.location = place
            event.notes = notes
            editor.eventStore = store
            editor.event = event
            editor.editViewDelegate = self
            controller = editor
        case .document(let title, let body):
            guard UIPrintInteractionController.isPrintingAvailable else {
                return reply(false, 503, "Printing unavailable")
            }
            let panel = UIPrintInteractionController.shared
            let info = UIPrintInfo(dictionary: nil)
            info.jobName = title
            info.outputType = .general
            panel.printInfo = info
            let format = UISimpleTextPrintFormatter(text: body)
            format.font = .systemFont(ofSize: 12)
            format.color = .black
            format.perPageContentInsets = UIEdgeInsets(top: 36, left: 36, bottom: 36, right: 36)
            panel.printFormatter = format
            printing = true
            let done: UIPrintInteractionController.CompletionHandler = { [weak self] controller, _, _ in
                self?.printing = false
                controller.printFormatter = nil
            }
            let anchor = CGRect(x: root.bounds.midX, y: root.bounds.midY, width: 1, height: 1)
            let shown = root.traitCollection.userInterfaceIdiom == .pad
                ? panel.present(from: anchor, in: root, animated: true, completionHandler: done)
                : panel.present(animated: true, completionHandler: done)
            if !shown {
                printing = false
                panel.printFormatter = nil
                return reply(false, 503, "Printing unavailable")
            }
            return reply(true, 200, "")
        case .web(let url):
            controller = SFSafariViewController(url: url)
        }
        parent.present(controller, animated: true) { reply(true, 200, "") }
    }

    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true)
    }

    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        controller.dismiss(animated: true)
    }

    func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
        controller.dismiss(animated: true)
    }
}

extension Modules {
    func installCompose(root: UIView) {
        let composer = Compose()
        composer.root = root
        for (module, method) in [("mail", "compose"), ("sms", "compose"), ("calendar", "compose"), ("browser", "open"), ("print", "text")] {
            register(module, method) { args, reply in composer.show(module + "." + method, args, reply) }
        }
    }
}
#endif
