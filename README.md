# Playout Gap

A voice assistant can keep playing buffered audio after a client requests cancellation. This MoonBit library measures how long the client renderer takes to stop. It needs no microphone, transcripts, audio files, server or API key.

## A reproducible question

A user finishes at 100 ms. The app receives a first audio chunk at 260 ms and starts rendering it at 500 ms. The user interrupts at 900 ms. The client requests cancellation at 940 ms. Rendering stops at 1150 ms. How long did the speaker have to wait for the response to start, and how long did the app keep rendering after the interruption?

The answer is 400 ms to first playback and 250 ms from interruption to stop. Of this tail, 40 ms precedes the cancellation request and 210 ms follows it. A request by itself gives no evidence that playback stopped.

## Try the prototype

With the [MoonBit toolchain](https://www.moonbitlang.com/download) installed, run the following commands at the project root. The prototype was checked on moon 0.1.20261218 with moonc 1.0.0-rc3.

```sh
moon test
moon run cmd/demo
```

The first result includes `response_ms: 400` and `tail_ms: 250`. The second omits the stop event. It reports `missing_play_stop` and omits both `tail_ms` and `drain_ms`. For events you already have in memory, call `measure(Array[Event])`. The batch parser, summaries and regression checks below are proposed work.

## Inspect one reply from a file

With Node.js 20 or newer, use the compiled MoonBit reader on [these six lines](examples/reply.jsonl).

```sh
moon build --target js --release
node bin/turn.mjs < examples/reply.jsonl
node --test test/turn.test.mjs
```

The command reads up to 64 KiB of UTF-8 on standard input. It prints a [report](inspector/README.mbt.md) with timestamps and source lines. A valid partial trace exits 0 with explicit findings. Invalid input exits 2 with a short diagnostic on standard error and no partial report. Keep only opaque identifiers, a marker and a timestamp in each [event](codec/README.mbt.md). No dependencies to install and no network requests.

## Inspect the same trace visually

After the JavaScript build above, run `node web/pack.mjs`. Open `_build/offline/Playout-Gap.html` locally. Its embedded MoonBit reader and sample run offline. There is no server or setup step.

Select **Total tail** to trace the rendered interval back to the interruption and stop lines. **Missing stop** hides the unmeasured duration. **Zero tail** shows a measured 0 ms as a ring. **Late start** shows what happens when a cancelled reply starts playing. **Edit trace** or **Open JSONL** replaces the example with your data. The report includes the supplied identifiers.

To check the packaged reader, run `node --test test/bundle.test.mjs` after packing.

## Follow a reply while it is playing

Use `Recorder::new()` once per response in a serialized callback or event loop. Call `push` whenever a marker arrives. At most six timestamps are kept, even if transport retries repeat an event thousands of times. The first event binds the recorder to one session, turn and clock. After any failed push, discard it. Catching an error cannot make the remaining prefix look valid.

```mbt
let recorder = @gap.Recorder::new()
for event in observations {
  recorder.push(event)
  let current = recorder.snapshot()
  println(ToJson::to_json(current).stringify())
}
```

Import the package as `@gap` and call from a function that can raise `Failure`. Snapshots stand on their own. A missing stop today can become a measured tail in a later snapshot, and a delayed interruption marker can invalidate the interpretation of an earlier response. Keep the latest valid snapshot when the trace is complete.

## What the timestamps mean

See [the measurement rules](DESIGN.md) for clock origins, partial traces and causal checks.

Each response uses a single session, turn and client clock. Use whole milliseconds from a common local origin in the range 0 to 2,147,483,647. Subtract an origin before exporting long-running clock values. Choose opaque identifiers and avoid contact details.

| Marker | Observed boundary |
|---|---|
| `user_end` | The client marks the end of the user turn that triggered this response. |
| `first_chunk` | The first audio data for this response reaches the client. |
| `play_start` | The renderer begins the first output buffer for this response. |
| `interrupt` | The client detects new speech interrupting this response. |
| `cancel` | The client requests a stop. This says nothing about when the server stopped sending data. |
| `play_stop` | The renderer stops the last output buffer for this response. |

The first chunk and rendering interval can be observed separately. An interruption before playback excludes the ordinary response and interruption tail. A subsequent cancellation during playback can still yield a measured drain. An earlier cancellation followed by a late playback start is flagged separately. A cancellation after playback stops cannot produce a drain. Equal timestamps at millisecond resolution count as simultaneous. Missing evidence yields an absent metric.

## Proposed scope

- Extend the single-response reader to multi-response JSON Lines with session, turn, clock, kind and ms. Use opaque identifiers and a monotonic clock local to a single device.
- Group by session and response turn even when delivery order changes. Detect different clocks, contradicting observations, missing events and playback after cancellation.
- Separate response delay, first chunk arrival, buffering, interruption handling and playback stop. Preserve evidence per turn. Report sample sizes and nearest-rank percentiles only for observed intervals.
- Offer a library and a command-line report that can fail a regression check. Include a reproducible example, tests and a small, offline benchmark.

The instrument is the client renderer. These events cannot establish acoustic silence, what a person heard, why someone interrupted or whether the app understood them. Upstream model timestamps must first be mapped to the same local clock. Never place a transcript, a person's name or a recording in the trace.

## Review cases

| Trace | Expected observation |
|---|---|
| Complete turn above | 160 ms to first chunk, 240 ms to render, 400 ms overall. Tail splits into 40 + 210 ms. |
| Cancel without stop | No stop latency. Identify missing evidence and omit that interval from statistics. |
| Same turn ID in another session | Independent records. |
| Repeat the same event | Count it once and identify the duplicate. Conflicting values invalidate the turn. |
| Interruption after stop | Flag the inconsistency. Never turn a negative duration into zero. |
| Playback starts after a cancellation request | Flag the late start. Exclude it from ordinary response statistics. |
| Unexpected key or malformed record | Reject the input with a line number without echoing the line. |

Original work in progress. AI helped with design, implementation and tests. Examples use invented timestamps. For context on published per-stage latency metrics, see [LiveKit data hooks](https://docs.livekit.io/testing/observability/data/). The schema here is independent and expects explicit client playback observations.
