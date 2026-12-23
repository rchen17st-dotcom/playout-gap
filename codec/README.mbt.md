# Decode a single playback event

Import `rchen17st-dotcom/playout_gap/codec` as `@codec`. Decode each
record before passing events for one response to `@playout_gap.measure`.

```mbt check
///|
test {
  let line =
    #|{"session":"s1","turn":"r4","clock":"client","kind":"play_start","ms":500}
  let event = @codec.decode(line)
  assert_eq(event.ms, 500)
}
```

Each JSON object has exactly five unique keys in any order. Surrounding JSON
whitespace counts toward the limit of 4,096 UTF-16 code units. Names and
values are checked after JSON escape decoding.

- `session`, `turn` and `clock` are opaque IDs of 1–128 ASCII letters, digits,
  dots, underscores or hyphens. Keep real names and transcripts out of traces.
- `kind` is `user_end`, `first_chunk`, `play_start`, `interrupt`, `cancel` or
  `play_stop`.
- `ms` is a decimal integer from 0 through 2,147,483,647 with no sign,
  fraction, exponent, quotes or padding with leading zeros.

Malformed records raise `Failure` with a fixed message. To locate a bad
record in a file, add its line number in the caller and leave out the input.
