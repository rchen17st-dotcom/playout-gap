///|
fn row(
  kind : String,
  ms : Int32,
  clock~ : String = "local",
) -> @playout_gap.Event {
  { session: "a", turn: "1", kind, ms, clock, }
}

///|
test "packet arrival and cancellation are separate from playback" {
  let m = @playout_gap.measure([
    row("cancel", 940),
    row("first_chunk", 260),
    row("user_end", 100),
    row("interrupt", 900),
    row("play_start", 500),
    row("play_stop", 1150),
    row("first_chunk", 260),
  ])
  assert_true(m.response_ms == Some(400) && m.to_chunk_ms == Some(160))
  assert_true(m.buffering_ms == Some(240) && m.duplicates == 1)
  assert_true(m.to_cancel_ms == Some(40) && m.tail_ms == Some(250))
  assert_true(m.drain_ms == Some(210) && m.findings.is_empty())
}

///|
test "missing stop does not become zero" {
  let m = @playout_gap.measure([
    row("play_start", 100),
    row("interrupt", 800),
    row("cancel", 800),
  ])
  assert_true(m.tail_ms is None && m.drain_ms is None)
  assert_true(m.to_cancel_ms == Some(0))
  assert_true(m.findings.contains("missing_play_stop"))
}

///|
test "clock mismatch cannot produce a latency" {
  let r = Some(
    @playout_gap.measure([
      row("user_end", 5),
      row("play_start", 50, clock="other"),
    ]),
  ) catch {
    _ => None
  }
  assert_true(r is None)
}

///|
test "a first render after cancellation is a distinct failure" {
  let m = @playout_gap.measure([
    row("user_end", 0),
    row("first_chunk", 10),
    row("interrupt", 15),
    row("cancel", 30),
    row("play_start", 60),
    row("play_stop", 70),
  ])
  assert_true(m.response_ms is None && m.tail_ms is None && m.drain_ms is None)
  assert_true(
    m.findings.contains("play_after_cancel") &&
    m.findings.contains("interrupt_before_play"),
  )
}

///|
test "an impossible interval and conflicting timestamps are rejected" {
  for
    events in [
      [row("play_start", 60), row("play_stop", 70), row("interrupt", 71)],
      [row("first_chunk", 2), row("first_chunk", 3)],
    ] {
    let m = Some(@playout_gap.measure(events)) catch { _ => None }
    assert_true(m is None)
  }
}

///|
test "cancel can arrive during playback after an earlier interruption" {
  let m = @playout_gap.measure([
    row("user_end", 10),
    row("first_chunk", 75),
    row("interrupt", 90),
    row("play_start", 120),
    row("cancel", 150),
    row("play_stop", 240),
  ])
  assert_true(m.findings.contains("interrupt_before_play"))
  assert_true(m.response_ms is None && m.tail_ms is None)
  assert_true(m.to_cancel_ms == Some(60))
  assert_true(m.drain_ms == Some(90))
}
