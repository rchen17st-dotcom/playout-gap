# Reading the timing evidence

Playout Gap uses one response ID within one session on one monotonic clock. Its earliest prototype accepted in-memory observations only. The library, one-response reader and offline viewer now share the same timing rules. AI assisted the implementation, tests and these engineering notes.

## Measurement boundaries

Instrument the player as close to the output callback as the platform permits. Timestamp the end of the user turn and speech interruption on that same client clock. Take the first delivery time at client ingress. A server timestamp, the first audio bytes and a successful cancellation request cannot establish physical playback. A renderer can queue audio that a listener hears later.

Use an opaque ID for every reply. Start a fresh session when the clock restarts. Convert timestamps to integer milliseconds relative to one fixed origin before logging, particularly on long-running devices. The largest accepted offset is 2,147,483,647 ms. An upstream recorder must decide which frame is the first rendered sample and which is the last. Retries of the same timestamp are allowed. Two different times for one marker create an ambiguous observation.

## How to interpret a partial trace

| Interval | Required pair | Additional evidence |
| --- | --- | --- |
| To first data | User end to first chunk | Both markers belong to one reply. |
| Buffering | First chunk to playback start | The time may include other client work. |
| Response | User end to playback start | No known interruption or cancellation before playback. |
| Request stop | Interruption to cancellation | An observed late request remains measurable even after a stop. |
| Drain | Cancellation to stop | Playback started by the time of cancellation. |
| Tail | Interruption to stop | Playback started by the time of interruption. |

For a continuous observed turn, `to_chunk_ms + buffering_ms = response_ms` and `to_cancel_ms + drain_ms = tail_ms` when all the respective quantities exist. Equal timestamps are simultaneous at the chosen resolution. Never substitute zero for an unknown quantity.

An interruption before playback might be followed by a start and then a cancellation during playback. Its drain remains measurable. The ordinary response and the interruption tail are withheld. If the renderer starts strictly after cancellation, a separate finding captures that failure. A stop marker on its own cannot establish when rendering began.

## Conflicts, retries and missing events

The partial order for delivery is user end → first chunk → start → stop. Interruption cannot precede user end or follow stop. Cancellation cannot precede user end or a known interruption. Arrival order in a log is irrelevant. A conflict invalidates the response immediately. Once rejected, a recorder cannot yield a valid snapshot.

A missing interruption is normal for an uninterrupted turn. If only a cancellation is present, the report flags it and leaves interruption latency unknown. A missing cancellation with an observed interruption and stop can still yield a tail if playback began on time. Missing stops withhold the corresponding durations. Current views cover a single response. A future batch analysis must count observed intervals and keep excluded records visible before comparing percentiles.

## Reproduce the boundary cases

Use the commands in the [README](README.md). In [the example](examples/reply.jsonl), 160 ms until delivery plus 240 ms of buffering gives a 400 ms response. A 40 ms cancellation delay and 210 ms drain give the 250 ms tail. Remove line 6 to check the missing-stop case. Repeating line 2 increments the duplicate count. Changing its timestamp on the repeat instead rejects the trace and reports that line.

The [evidence tests](evidence_test.mbt) check all 720 arrival orders, every nonempty subset of the six markers, tied timestamps and contradictions with omitted intermediate markers. The [reader tests](inspector/read_test.mbt) check line attribution and error isolation. None of these tests records audio, validates a hardware clock or certifies a production integration.
