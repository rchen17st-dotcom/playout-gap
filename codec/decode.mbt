///|
fn valid_id(text : String) -> Bool {
  text.length() >= 1 &&
  text.length() <= 128 &&
  text
  .iter()
  .all(c => {
    c.is_ascii_alphabetic() ||
    c.is_ascii_digit() ||
    c == '_' ||
    c == '-' ||
    c == '.'
  })
}

///|
/// Decode one JSON event. The input limit is 4096 UTF-16 code units.
/// Failures use fixed messages so logs never include rejected input.
pub fn decode(line : String) -> @playout_gap.Event raise Failure {
  guard line.length() <= 4096 else { raise Failure("event too long") }
  let value = @json.parse(
    line,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    _ => raise Failure("invalid JSON event")
  }
  guard value is Object(fields) &&
    fields.length() == 5 &&
    fields.get("session") is Some(String(session)) &&
    fields.get("turn") is Some(String(turn)) &&
    fields.get("clock") is Some(String(clock)) &&
    fields.get("kind") is Some(String(kind)) &&
    fields.get("ms") is Some(Number(ms, repr=Some(literal))) else {
    raise Failure("invalid event fields")
  }
  guard valid_id(session) && valid_id(turn) && valid_id(clock) else {
    raise Failure("invalid event identifier")
  }
  guard kind
    is ("user_end"
    | "first_chunk"
    | "play_start"
    | "interrupt"
    | "cancel"
    | "play_stop") else {
    raise Failure("unknown event kind")
  }
  // Parsing a number as Double alone would accept -0, 1.0 and 1e0.
  // All integers in the allowed range are represented exactly.
  guard literal.length() <= 10 &&
    literal.iter().all(c => c.is_ascii_digit()) &&
    ms <= 2147483647.0 else {
    raise Failure("invalid millisecond timestamp")
  }
  { session, turn, clock, kind, ms: ms.to_int(), }
}
