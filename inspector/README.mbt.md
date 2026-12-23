# One response from JSON Lines

Read a complete or partial response with `@inspector.read(text)`. For JavaScript, compile the inspector with `moon build --target js --release` and use `inspectTrace(text)` from the resulting ES module. The JavaScript function returns a JSON **string**.

Input consists of one [event](../codec/README.mbt.md) per line, all for the same session, turn and clock. LF or CRLF is fine. Blank records are errors. One final line terminator is optional. Limit input to 65,536 UTF-16 code units and each record to 4,096, including any CR. Repeated identical markers count toward duplicates. The first line for each marker is retained.

- A valid report contains `ok: true`, the measurement and up to six markers with one-based line numbers. Missing intervals are omitted. A zero is always measured.
- A rejected report contains `ok: false`, an empty markers array and the failure message and line. Line zero indicates a whole-document error. A contradiction points to the newly read line. No trace contents are returned in an error.
- A success describes the supplied events. Check the findings and observed fields separately before drawing conclusions about playback.
