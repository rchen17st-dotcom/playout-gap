///|
let stop =
  #|{"session":"demo","turn":"19","clock":"local","kind":"play_stop","ms":300}

///|
let render =
  #|{"session":"demo","turn":"19","clock":"local","kind":"play_start","ms":30}

///|
test "line references survive reordering, CRLF and identical retries" {
  let report = @inspector.read([stop, stop, render, ""].join("\r\n"))
  assert_true(report.ok && report.failure is None)
  guard report.measurement is Some(m) else { fail("no measurement") }
  assert_true(m.duplicates == 1 && m.response_ms is None)
  assert_true(report.markers.length() == 2)
  assert_eq(report.markers[0].line, 1)
  assert_eq(report.markers[1].line, 3)
  assert_eq(report.markers[1].kind, "play_start")
  assert_eq(report.markers[0].ms, 300)
}

///|
test "reject an invalid line or mixed response without leaking the valid prefix" {
  for
    bad in [
      "PRIVATE",
      "",
      render.replace(old="demo", new="PRIVATE"),
      render.replace(old="local", new="PRIVATE"),
      render.replace(old="30}", new="301}"),
      render.replace(old="19", new="other"),
      stop.replace(old="300", new="400"),
    ] {
    let text = [stop, bad, render].join("\n")
    let report = @inspector.read(text)
    assert_true(
      !report.ok && report.measurement is None && report.markers.is_empty(),
    )
    guard report.failure is Some(reason) else { fail("missing reason") }
    assert_eq(reason.line, 2)
    assert_true(!reason.message.is_empty())
    let output = @inspector.inspect_trace(text)
    assert_false(output.contains("PRIVATE"))
    assert_false(output.contains("demo"))
    assert_false(output.contains(".mbt"))
    assert_false(output.contains("FAILED"))
  }
}

///|
test "distinguish a missing observation from zero, empty and oversized input" {
  let text = @inspector.inspect_trace(render)
  assert_false(text.contains("tail_ms"))
  let same = render.replace(old="play_start", new="interrupt")
  let zero = stop.replace(old="300", new="30")
  let report = @inspector.read([render, same, zero].join("\n"))
  guard report.measurement is Some(m) else { fail("missing report") }
  assert_true(m.tail_ms == Some(0))
  assert_true(!@inspector.read("").ok)
  assert_true(!@inspector.read(" ".repeat(65537)).ok)
}
