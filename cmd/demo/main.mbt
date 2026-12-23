///|
fn main {
  let sample : Array[@gap.Event] = []
  for
    kind, ms in {
      "user_end": 100,
      "first_chunk": 260,
      "play_start": 500,
      "interrupt": 900,
      "cancel": 940,
      "play_stop": 1150,
    } {
    sample.push({
      session: "session-A",
      turn: "reply-1",
      clock: "client",
      kind,
      ms,
    })
  }
  for events in [sample, sample.filter(e => e.kind != "play_stop")] {
    let result = @gap.measure(events) catch {
      _ => {
        eprintln("invalid example")
        return
      }
    }
    println(ToJson::to_json(result).stringify(indent=2))
  }
}
