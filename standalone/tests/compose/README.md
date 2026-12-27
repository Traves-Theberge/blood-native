# System composers

Call these methods only in response to an explicit user action. The host opens a visible draft, web page or print panel. A 200 with an empty body means the system accepted the handoff. The user can still cancel. The app receives no sent, saved, printed or delivery result.

| Module and method | Arguments in order |
| --- | --- |
| `mail.compose` | One simple ASCII email address, a single-line subject, plain text body |
| `sms.compose` | One phone number with 3 to 15 digits and optional leading plus, plain text body |
| `calendar.compose` | Nonblank title, start and end as whole Unix milliseconds, location, notes |
| `print.text` | Nonblank single-line job title and nonblank plain text body |
| `browser.open` | One lowercase https URL with a host and no embedded credentials |

Use empty strings for unused subject, body, location and notes. Times must fall between 1970 and the end of 9999 UTC with the end strictly after the start. Encode URL spaces as `%20`. Invalid arguments return 400. A busy or inactive host can return 409. An unavailable native handler returns 503.

Printing always opens system print UI for confirmation. The job title is limited to 128 UTF-16 code units and the body to 16,384. iOS uses a simple text formatter. Android lays out the document at 12 points and renders selected PDF pages, with a 256-page limit for very narrow media or long runs of newlines. Layout errors appear inside the print panel.

iOS uses MessageUI, the system EventKit editor and Safari Services. Android uses SENDTO for messages, INSERT for a calendar event and VIEW for a web page. The Android handler may ignore draft fields or open a verified app link. These methods do not request direct SMS or calendar access.

Run `standalone/tests/compose/run.sh emulator-5580` from the repository root. The tests build Swift drafts and Android intents in isolation and check Android text pagination. They never open a composer, submit a print job or send anything. On a device, open each draft from a button, verify the fields, cancel and open it again. Confirm that an unavailable mail account or missing handler produces an error.
