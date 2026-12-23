# Playout Gap

When a voice assistant stops sending audio, its playback buffer can keep talking. This MoonBit project measures that gap from small, local event traces. It needs no microphone, transcripts, audio files, server or API key.

## A reproducible question

A user finishes at 100 ms. The app receives a first audio chunk at 260 ms and starts rendering it at 500 ms. The user interrupts at 900 ms. The client requests cancellation at 940 ms. Rendering stops at 1150 ms. How long did the speaker have to wait for the response to start, and how long did the app keep rendering after the interruption?

The answer is 400 ms to first playback and 250 ms from interruption to stop. Of this tail, 40 ms precedes the cancellation request and 210 ms follows it. A request by itself gives no evidence that playback stopped.

## Try the prototype

With the [MoonBit toolchain](https://www.moonbitlang.com/download) installed, run the following commands at the project root. The prototype was checked on moon 0.1.20261218 with moonc 1.0.0-rc3.

```sh
moon test
moon run cmd/demo
```

The first result includes `response_ms: 400` and `tail_ms: 250`. The second omits the stop event. It reports `missing_play_stop` and omits both `tail_ms` and `drain_ms`. The pilot exposes `measure(Array[Event])` for a single turn. The batch parser, summaries and regression checks below are proposed work.

## Proposed scope

- Accept one JSON object per line with only session, turn, clock, kind and ms. Use opaque identifiers and a monotonic clock local to a single device.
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
