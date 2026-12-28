import Foundation

guard case let .mail(address, subject, body) = ComposeDraft("mail.compose", ["first+last@example.org", "Note", "One\nTwo"]) else { fatalError() }
precondition(address == "first+last@example.org" && subject == "Note" && body == "One\nTwo")
guard case .sms("+15550100", "Hello") = ComposeDraft("sms.compose", ["+15550100", "Hello"]) else { fatalError() }
guard case let .event(title, start, end, place, notes) = ComposeDraft("calendar.compose", ["Visit", 1000, 2000, "Park", "Note"]) else { fatalError() }
precondition(title == "Visit" && start.timeIntervalSince1970 == 1 && end.timeIntervalSince1970 == 2 && place == "Park" && notes == "Note")
guard case let .web(url) = ComposeDraft("browser.open", ["https://example.org/?q=a%20b"]) else { fatalError() }
precondition(url.absoluteString == "https://example.org/?q=a%20b")
guard case .document("Example", "Line 1\nLine 2") = ComposeDraft("print.text", ["Example", "Line 1\nLine 2"]) else { fatalError() }
guard case .web = ComposeDraft("browser.open", ["https://[2001:db8::1]/"]) else { fatalError() }
let invalid: [(String, [Any])] = [
    ("print.text", ["", "hi"]), ("print.text", ["Title", " "]), ("print.text", ["Test\n", "abc"]),
    ("print.text", [String(repeating: "x", count: 129), "abc"]), ("print.text", ["Test", String(repeating: "x", count: 16385)]),
    ("print.text", ["Test", "abc", true]), ("print.text", ["Test", 3]),
    ("mail.compose", []), ("mail.compose", ["a@b.co", "a\nBcc: bad", ""]), ("mail.compose", ["a@b.co?cc=x", "", ""]),
    ("sms.compose", ["+123,456", "hi"]), ("sms.compose", [123, "hi"]),
    ("calendar.compose", ["Hi", true, 2, "", ""]), ("calendar.compose", ["Hi", 2, 1, "", ""]),
    ("calendar.compose", ["Hi", 1.5, 2, "", ""]), ("calendar.compose", [" ", 1, 2, "", ""]),
    ("browser.open", ["javascript:alert(1)"]), ("browser.open", ["https://x@y.org/"]),
    ("browser.open", ["https://[2001:::1]/"]), ("browser.open", ["https://[::1]:0"]),
    ("browser.open", ["https://user@[::1]/"]), ("browser.open", ["https://"]), ("browser.open", ["https://example.org:98765/"])
]
for (name, args) in invalid { precondition(ComposeDraft(name, args) == nil) }
print("Passed six drafts and \(invalid.count) rejected inputs")
