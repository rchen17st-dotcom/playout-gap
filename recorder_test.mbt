///|
test "take snapshots while waiting for the renderer to report the stop" {
  let r = @playout_gap.Recorder::new()
  let none = Some(r.snapshot()) catch { _ => None }
  assert_true(none is None)
  let events = [
    row("user_end", 10),
    row("play_start", 70),
    row("interrupt", 90),
    row("cancel", 95),
  ]
  for event in events {
    r.push(event)
  }
  let early = r.snapshot()
  assert_true(early.response_ms == Some(60) && early.tail_ms is None)
  let stop = row("play_stop", 150)
  r.push(stop)
  events.push(stop)
  let late = r.snapshot()
  assert_true(late == @playout_gap.measure(events))
  assert_true(late.tail_ms == Some(60) && late.drain_ms == Some(55))
  assert_true(early.findings.contains("missing_play_stop"))
  assert_true(!late.findings.contains("missing_play_stop"))
  late.findings.push("client_only")
  assert_true(!r.snapshot().findings.contains("client_only"))
}

///|
test "retries do not replace observations" {
  let r = @playout_gap.Recorder::new()
  r.push(row("play_start", 42))
  for _ in 0..<10000 {
    r.push(row("play_start", 42))
  }
  r.push(row("user_end", 3))
  let m = r.snapshot()
  assert_true(m.duplicates == 10000 && m.response_ms == Some(39))
}

///|
test "catching a rejected event cannot make a bad trace look clean" {
  for
    rejected in [
      row("play_start", 41),
      row("play_stop", 35),
      row("interrupt", 49, clock="remote"),
      row("other", 55),
      row("user_end", -1),
    ] {
    let r = @playout_gap.Recorder::new()
    r.push(row("play_start", 42))
    let accepted = try {
      r.push(rejected)
      true
    } catch {
      _ => false
    }
    let result = Some(r.snapshot()) catch { _ => None }
    let recovered = try {
      r.push(row("play_stop", 65))
      true
    } catch {
      _ => false
    }
    assert_true(!accepted && result is None && !recovered)
  }
}
