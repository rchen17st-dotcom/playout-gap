///|
/// Session and turn together identify the response being monitored.
/// Clock names must refer to one monotonic time base, in milliseconds.
#derive(Eq, ToJson)
pub(all) struct Event {
  session : String
  turn : String
  clock : String
  kind : String
  ms : Int32
}

///|
/// Unobserved or unreliable intervals remain absent. A measured zero is valid.
#derive(Eq, ToJson)
pub(all) struct Measurement {
  session : String
  turn : String
  clock : String
  to_chunk_ms : Int32?
  buffering_ms : Int32?
  response_ms : Int32?
  to_cancel_ms : Int32?
  drain_ms : Int32?
  tail_ms : Int32?
  duplicates : Int32
  findings : Array[String]
}

///|
fn interval(times : Map[String, Int32], a : String, b : String) -> Int32? {
  match (times.get(a), times.get(b)) {
    (Some(t0), Some(t1)) if t0 <= t1 => Some(t1 - t0)
    _ => None
  }
}

///|
fn is_after(times : Map[String, Int32], a : String, b : String) -> Bool {
  match (times.get(a), times.get(b)) {
    (Some(t0), Some(t1)) => t0 > t1
    _ => false
  }
}

///|
fn valid_kind(kind : String) -> Bool {
  match kind {
    "user_end"
    | "first_chunk"
    | "play_start"
    | "interrupt"
    | "cancel"
    | "play_stop" => true
    _ => false
  }
}

///|
/// Inspect the first render boundary and final stop for one response.
/// Accept packets in any order. A conflicting observation is ambiguous.
pub fn measure(events : Array[Event]) -> Measurement raise Failure {
  let recorder = Recorder::new()
  for event in events {
    recorder.push(event)
  }
  recorder.snapshot()
}

///|
/// One live response with at most six distinct markers. Use a fresh recorder
/// for each new (session, turn). Discard this instance after any push failure.
struct Recorder {
  mut first : Event?
  times : Map[String, Int32]
  mut duplicates : Int32
  mut rejected : Bool
}

///|
/// Start empty. A snapshot needs at least one event.
pub fn Recorder::new() -> Recorder {
  { first: None, times: Map([]), duplicates: 0, rejected: false, }
}

///|
/// Append one observation. Repeats count once more in the duplicate counter.
/// A contradictory event invalidates the entire response, even if caught.
pub fn Recorder::push(self : Recorder, e : Event) -> Unit raise Failure {
  guard !self.rejected else { raise Failure("invalid turn") }
  // Latch on entry so every failure path prevents use of a misleading prefix.
  self.rejected = true
  guard !e.session.is_empty() && !e.turn.is_empty() && !e.clock.is_empty() else {
    raise Failure("empty identifier")
  }
  guard valid_kind(e.kind) && e.ms >= 0 else { raise Failure("invalid event") }
  if self.first is Some(first) {
    guard e.session == first.session && e.turn == first.turn else {
      raise Failure("mixed response keys")
    }
    guard e.clock == first.clock else { raise Failure("incomparable clocks") }
  } else {
    self.first = Some(e)
  }
  match self.times.get(e.kind) {
    Some(t) if t == e.ms => {
      guard self.duplicates < 2147483647 else {
        raise Failure("too many duplicate events")
      }
      self.duplicates += 1
    }
    Some(_) => raise Failure("conflicting observations")
    None => {
      self.times[e.kind] = e.ms
      check_order(self.times)
    }
  }
  self.rejected = false
}

///|
fn check_order(times : Map[String, Int32]) -> Unit raise Failure {
  // Check causal ordering even when an intermediate event was not recorded.
  let chain = ["user_end", "first_chunk", "play_start", "play_stop"]
  let mut last = -1
  for kind in chain {
    if times.get(kind) is Some(t) {
      guard t >= last else { raise Failure("inconsistent playback timing") }
      last = t
    }
  }
  guard !is_after(times, "user_end", "interrupt") &&
    !is_after(times, "user_end", "cancel") &&
    !is_after(times, "interrupt", "cancel") &&
    !is_after(times, "interrupt", "play_stop") else {
    raise Failure("inconsistent interruption timing")
  }
}

///|
/// Measure the available evidence without sealing the turn. The result owns
/// its findings. Later pushes cannot change an earlier snapshot.
pub fn Recorder::snapshot(self : Recorder) -> Measurement raise Failure {
  guard !self.rejected else { raise Failure("invalid turn") }
  guard self.first is Some(first) else { raise Failure("empty turn") }
  let times = self.times
  let issues : Array[String] = []
  for kind in ["user_end", "first_chunk", "play_start", "play_stop"] {
    if !times.contains(kind) {
      issues.push("missing_" + kind)
    }
  }
  if times.contains("interrupt") && !times.contains("cancel") {
    issues.push("missing_cancel")
  }
  if times.contains("cancel") && !times.contains("interrupt") {
    issues.push("cancel_without_interrupt")
  }
  let late_cancel = is_after(times, "cancel", "play_stop")
  if late_cancel {
    issues.push("cancel_after_stop")
  }
  let late_start = is_after(times, "play_start", "cancel")
  let preplay = is_after(times, "play_start", "interrupt")
  if late_start {
    issues.push("play_after_cancel")
  }
  if preplay {
    issues.push("interrupt_before_play")
  }
  let ordinary = !late_start && !preplay
  // A stop boundary does not establish that playback was active earlier.
  let started = times.contains("play_start")
  {
    session: first.session,
    turn: first.turn,
    clock: first.clock,
    to_chunk_ms: interval(times, "user_end", "first_chunk"),
    buffering_ms: interval(times, "first_chunk", "play_start"),
    response_ms: if ordinary {
      interval(times, "user_end", "play_start")
    } else {
      None
    },
    to_cancel_ms: interval(times, "interrupt", "cancel"),
    // An early interruption may still lead to a cancellation during playback.
    drain_ms: if started && !late_start {
      interval(times, "cancel", "play_stop")
    } else {
      None
    },
    tail_ms: if started && !preplay {
      interval(times, "interrupt", "play_stop")
    } else {
      None
    },
    duplicates: self.duplicates,
    findings: issues,
  }
}
