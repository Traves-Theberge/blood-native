# SQLite batches

Call `sqlite.batch` with one nonempty array. Each item is a pair of SQL text and positional values, just like `sqlite.execute`. Send the following JSON as the call arguments.

```json
[
  [
    ["CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, body TEXT UNIQUE)", []],
    ["INSERT INTO notes (body) VALUES (?)", ["First draft"]],
    ["SELECT body FROM notes WHERE body = ?", ["First draft"]]
  ]
]
```

Each statement sees changes from earlier statements. Success returns 200 and a JSON array in input order. Each item has `columns`, `rows` and `changes`. Reads and schema operations report zero changes. The example returns one inserted row count and then a query result containing First draft.

A malformed request, an invalid statement or incorrect bindings return 400. A constraint failure returns 409, including a deferred constraint checked at commit. A database failure returns 500. A failed batch rolls back all of its statements. Run the example a second time to trigger the unique constraint.

Use one SELECT, INSERT, REPLACE, DELETE, UPDATE, CREATE, DROP or ALTER per pair. Use plain question marks for parameters. Bind strings, numbers, booleans, nulls or blob objects such as `{"base64":"AAH/"}`. Use SELECT for results. Avoid comments, RETURNING clauses, named parameters, transaction commands and PRAGMAs. The host opens one connection for the batch and owns the transaction.

Run the tests from the repository root with your booted iPhone simulator identifier and Android emulator serial.

```sh
standalone/ios/tests/modules.sh "$IOS_UDID"
standalone/android/tests/services.sh "$ANDROID_SERIAL"
```
