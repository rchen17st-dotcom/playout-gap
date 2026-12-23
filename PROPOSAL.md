# Can a voice assistant stop talking when interrupted?

**Project** Playout Gap, a MoonBit library and offline trace checker for teams building spoken interfaces.

## Problem

A model can deliver a first chunk long before a client begins playing it. A cancellation request can succeed while old audio is still being rendered. Teams comparing two builds need to isolate those delays and know how many turns have enough evidence for a fair comparison. A missing stop event can otherwise make a broken recorder look like an improvement.

## Approach

Use one client's monotonic clock and one response identifier within each session. Accept six named markers in JSON Lines, validate identifiers and integer times, and group by the pair of session ID and response ID. Measure the response and interruption intervals separately. Preserve exact duplicates as counts, refuse to reconcile contradictions and flag playback that begins after cancellation. Emit a per-turn report with source lines, observed sample counts and nearest-rank p50 and p95. Include a command-line threshold check that distinguishes missing evidence from a measured zero.

This is a new implementation. A search of Mooncakes and GitHub found audio codecs, speech recognition and WebRTC packages. I did not find a MoonBit library that reconstructs interruption tails and excludes missing or contradictory playback evidence from latency checks. The project complements those tools. It measures timestamps supplied by the caller, with no new audio capture or network dependency.

## Starting point and proposed work

The initial prototype measures a single turn in memory, with a runnable example and five tests. The proposed work for the event is a multi-turn reader, strict validation, traceable batch statistics, a command-line regression check, an independent reference comparison and reproducible examples. New work will be identifiable from the initial pilot. The project uses AI assistance and documents what was checked and what remains unknown.

## Evidence for review

- Demonstrate that 160 ms to the first chunk plus 240 ms of buffering produces a 400 ms response, and that a 40 ms cancel delay can coexist with a 250 ms interruption tail.
- Omit the final stop. Preserve the measured response and withhold the unobserved tail. Demonstrate a distinct failure when a cancelled response starts late.
- Reorder and duplicate observations. Verify invariants with multiple independent sessions, malformed lines, small and large samples, and intentionally conflicting clocks.
- Provide an MIT-licensed package, documented public API, example input and expected output, and CI for checking, building and testing. No proprietary traces, credentials or recordings are needed.
