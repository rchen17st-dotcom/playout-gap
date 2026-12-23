///|
fn sample(ms : String) -> String {
  "{\"session\":\"s\",\"turn\":\"t\",\"clock\":\"c\",\"kind\":\"cancel\",\"ms\":" +
  ms +
  "}"
}

///|
fn rejects(line : String) -> Unit raise {
  let ok = try {
    @codec.decode(line) |> ignore
    false
  } catch {
    Failure(message) => {
      assert_false(message.contains("PRIVATE"))
      true
    }
  }
  assert_true(ok)
}

///|
test "decode by key, preserving escaped identifiers and exact numeric limits" {
  let event = @codec.decode(
    " \r\n\t{\"ms\":2147483647,\"cl\\u006fck\":\"C-0\",\"kind\":\"\\u0063ancel\",\"turn\":\"a_5.z\",\"session\":\"\\u0053\"}\t ",
  )
  assert_eq(event.ms, 2147483647)
  assert_eq(event.kind, "cancel")
  assert_eq(event.turn, "a_5.z")
  assert_eq(event.clock, "C-0")
  assert_eq(event.session, "S")
  assert_eq(@codec.decode(sample("0")).ms, 0)
}

///|
test "all supported markers are recognized exactly" {
  for
    kind in [
      "user_end", "first_chunk", "play_start", "interrupt", "cancel", "play_stop",
    ] {
    let event = @codec.decode(sample("12").replace(old="cancel", new=kind))
    assert_eq(event.kind, kind)
  }
  for other in ["", "Cancel", "play", "cancel ", "PRIVATE"] {
    rejects(sample("12").replace(old="cancel", new=other))
  }
}

///|
test "check the timestamp spelling before converting to a machine integer" {
  for
    ms in [
      "-0",
      "-1",
      "+1",
      "01",
      "1e0",
      "1E+1",
      "1.0",
      "0.00",
      ".25",
      "2147483648",
      "4294967296",
      "9007199254740993",
      "9".repeat(500),
      "1e900",
      "1e-900",
      "\"12\"",
      "true",
      "null",
      "{}",
      "[12]",
      "",
    ] {
    rejects(sample(ms))
  }
}

///|
test "reject invalid documents, unexpected fields and duplicate decoded names" {
  for
    line in [
      "",
      "null",
      "[]",
      "{}",
      sample("1") + sample("2"),
      sample("0") + " PRIVATE",
      sample("1,\"ms\":1"),
      sample("1,\"m\\u0073\":4"),
      sample("1,\"PRIVATE\":1"),
      sample("1,\"PRIVATE\":1,\"PRIVATE\":2"),
      sample("1").replace(old="\"turn\":\"t\",", new=""),
      sample("1").replace(old="turn", new="PRIVATE"),
      sample("1").replace(old="\"c\"", new="33"),
      sample("1").replace(old="\"c\"", new="\"\\q\""),
      sample("1").replace(old="\"t\"", new="\"a\nb\""),
      sample("1").replace(old="\"s\"", new="null"),
      sample("1,"),
    ] {
    rejects(line)
  }
}

///|
test "identifier grammar applies uniformly after unescaping" {
  for marker in ["\"s\"", "\"t\"", "\"c\""] {
    for
      bad in [
        "",
        " ",
        "a b",
        "朋友",
        "is/email",
        "a@b",
        "\\t",
        "\\u0000",
        "x".repeat(129),
      ] {
      rejects(sample("0").replace(old=marker, new="\"" + bad + "\""))
    }
    let longest = "x".repeat(128)
    @codec.decode(sample("0").replace(old=marker, new="\"" + longest + "\""))
    |> ignore
  }
}

///|
test "the size bound includes whitespace" {
  let body = sample("7")
  let boundary = " ".repeat(4096 - body.length()) + body
  assert_eq(@codec.decode(boundary).ms, 7)
  rejects(boundary + " ")
}

///|
test "a decoded event can be measured directly by the parent package" {
  let started = @codec.decode(
    sample("30").replace(old="cancel", new="play_start"),
  )
  let end = @codec.decode(sample("10").replace(old="cancel", new="user_end"))
  let measured = @playout_gap.measure([started, end])
  assert_eq(measured.response_ms, Some(20))
}
