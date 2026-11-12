## Why

Since `TranscriptPane.track/2` reads the conversation in a `start_async` task, the patch that answers a conversation press names the new conversation in `data-transcript-of` and draws no turns. Axonn's `.TranscriptCopy` hook (`studio/FR-1005`) lets the copy go at that patch, so for the read's duration the person sees an empty transcript. Nothing on the page says the transcript is still being read, so the hook cannot wait for it.

`retrack/1`, called on every submit, still reads in place. It held Axonn's view for about 147 ms, while `track/2` now holds it for 7 to 10 ms.

## What Changes

- `Transcript.transcript/1` takes `reading?` and draws `#studio-transcript` with `aria-busy="true"` while it holds. `Chat.chat/1` takes `transcript_reading?` and passes it through.
- `retrack/1` reads through `track/2`'s `:transcript_read` task on a connected socket. Its read lands as `track/2`'s does: `@transcript_reading` names the conversation until then, `c:Host.tracked/1` runs when it lands, and a newer `track/2` or `retrack/1` supersedes it. An unconnected socket still reads in place.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The transcript has no requirement in `web-shell`, and the copy that waits on `aria-busy` is `studio/FR-1005`, Axonn's.

## Impact

- `lagrange_web_kit`: `TranscriptPane.retrack/1`, `Transcript.transcript/1`, `Chat.chat/1`. Tests in `test/lagrange_web/shell/live/transcript_pane_test.exs`.
- Axonn: passes `transcript_reading?={@transcript_reading != nil}` to `Chat.chat/1`, and its `.TranscriptCopy` hook holds the copy while `#studio-transcript` is `aria-busy` (task 2.1). Its `tracked/1` needs no change: it now also runs after a retrack's read.
- Reelsberry: no code change.

## Non-Goals

- Moving `data-transcript-of` to the patch where the turns land.
- Moving the copy hook or its CSS into the kit.
- Keeping the previous run's turns drawn while a retrack's read is in flight. The feed is reset at the retrack, as before, so a note stamped then is not placed among the old run's events.
- A test of the copy layer's motion or geometry.

## Consumers

- Axonn.
  Cost: one attribute on `Chat.chat/1` and one condition in `transcript_copy.js`.
  Escape hatch: without them the copy is let go as it is today.
