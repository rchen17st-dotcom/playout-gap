///|
/// The first line that supplied a particular marker.
#derive(ToJson)
pub struct Marker {
  kind : String
  ms : Int32
  line : Int32
}

///|
/// Lines start at 1. Zero is reserved for a document-level error.
#derive(ToJson)
pub struct Problem {
  line : Int32
  message : String
}

///|
/// A failed read includes no identifiers, markers or provisional timings.
#derive(ToJson)
pub struct Report {
  ok : Bool
  measurement : @gap.Measurement?
  markers : Array[Marker]
  failure : Problem?
}

///|
fn rejected(line : Int32, message : String) -> Report {
  {
    ok: false,
    measurement: None,
    markers: [],
    failure: Some({ line, message, }),
  }
}

///|
/// Parse one short response per call. Preserve original line numbers even
/// when repeated measurements are folded. LF and CRLF are both accepted.
pub fn read(text : String) -> Report {
  guard !text.is_empty() else { return rejected(0, "empty trace") }
  guard text.length() <= 65536 else { return rejected(0, "trace too long") }
  let recorder = @gap.Recorder::new()
  let markers : Array[Marker] = []
  let lines = text.split("\n").to_array()
  for i, raw in lines {
    if raw.is_empty() && i == lines.length() - 1 {
      break
    }
    let line = i + 1
    let event = @codec.decode(raw.to_owned()) catch {
      Failure(message) => return rejected(line, message)
    }
    recorder.push(event) catch {
      Failure(message) => return rejected(line, message)
    }
    if !markers.any(m => m.kind == event.kind) {
      markers.push({ kind: event.kind, ms: event.ms, line, })
    }
  }
  let measurement = recorder.snapshot() catch {
    Failure(message) => return rejected(0, message)
  }
  { ok: true, measurement: Some(measurement), markers, failure: None, }
}

///|
/// One string in, one JSON string out. This boundary is also used by the
/// local JavaScript tools so that both hosts share validation and timing.
#export_name("inspectTrace")
pub fn inspect_trace(text : String) -> String {
  ToJson::to_json(read(text)).stringify()
}
