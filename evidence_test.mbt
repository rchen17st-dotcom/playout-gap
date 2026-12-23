///|
/// Enumerate request, cancellation and render times in packet arrival order.
/// This permutation walk never sorts by the timestamps under test.
fn replay(
  events : Array[@playout_gap.Event],
  pos : Int32,
  expected : @playout_gap.Measurement,
) -> Int32 raise {
  if pos == events.length() {
    assert_true(@playout_gap.measure(events) == expected)
    return 1
  }
  let mut count = 0
  for i in pos..<events.length() {
    events.swap(i, pos)
    count += replay(events, pos + 1, expected)
    events.swap(i, pos)
  }
  count
}

///|
test "every possible arrival order produces the same interruption evidence" {
  let events = [
    row("user_end", 100),
    row("first_chunk", 260),
    row("play_start", 500),
    row("interrupt", 900),
    row("cancel", 940),
    row("play_stop", 1150),
  ]
  let expected : @playout_gap.Measurement = {
    session: "a",
    turn: "1",
    clock: "local",
    to_chunk_ms: Some(160),
    buffering_ms: Some(240),
    response_ms: Some(400),
    to_cancel_ms: Some(40),
    drain_ms: Some(210),
    tail_ms: Some(250),
    duplicates: 0,
    findings: [],
  }
  assert_eq(replay(events, 0, expected), 720)
}

///|
/// Bit positions correspond to end, chunk, start, interrupt, cancel, stop.
/// A tail or drain also needs a start marker to establish rendering.
fn observed(mask : Int32, required : Int32, ms : Int32) -> Int32? {
  if (mask & required) == required {
    Some(ms)
  } else {
    None
  }
}

///|
test "all 63 partial traces preserve exactly the observable intervals" {
  let kinds = [
    "user_end", "first_chunk", "play_start", "interrupt", "cancel", "play_stop",
  ]
  let times = [0, 160, 400, 800, 840, 1050]
  for mask in 1..<64 {
    let trace : Array[@playout_gap.Event] = []
    for i, kind in kinds {
      if (mask & (1 << i)) != 0 {
        trace.push(row(kind, times[i]))
      }
    }
    let m = @playout_gap.measure(trace)
    assert_true(m.to_chunk_ms == observed(mask, 1 + 2, 160))
    assert_true(m.buffering_ms == observed(mask, 2 + 4, 240))
    assert_true(m.response_ms == observed(mask, 1 + 4, 400))
    assert_true(m.to_cancel_ms == observed(mask, 8 + 16, 40))
    assert_true(m.drain_ms == observed(mask, 4 + 16 + 32, 210))
    assert_true(m.tail_ms == observed(mask, 4 + 8 + 32, 250))
    let zero = @playout_gap.measure(trace.map(e => { ..e, ms: 2147483647, }))
    assert_true(zero.response_ms == observed(mask, 1 + 4, 0))
    assert_true(zero.tail_ms == observed(mask, 4 + 8 + 32, 0))
    assert_true(zero.drain_ms == observed(mask, 4 + 16 + 32, 0))
    assert_true(m.findings == zero.findings)
  }
}

///|
test "reject every impossible pair even without the intervening markers" {
  let causal = [
    ("user_end", "first_chunk"),
    ("user_end", "play_start"),
    ("user_end", "play_stop"),
    ("user_end", "interrupt"),
    ("user_end", "cancel"),
    ("first_chunk", "play_start"),
    ("first_chunk", "play_stop"),
    ("play_start", "play_stop"),
    ("interrupt", "play_stop"),
    ("interrupt", "cancel"),
  ]
  for pair in causal {
    let (a, b) = pair
    for invalid in [[row(a, 2), row(b, 1)], [row(b, 1), row(a, 2)]] {
      let measured = Some(@playout_gap.measure(invalid)) catch { _ => None }
      assert_true(measured is None)
    }
  }
  let late = @playout_gap.measure([
    row("play_start", 1),
    row("interrupt", 3),
    row("play_stop", 4),
    row("cancel", 5),
  ])
  assert_true(late.findings.contains("cancel_after_stop"))
  assert_true(late.drain_ms is None && late.tail_ms == Some(1))
}
