## 1. The kit

- [x] 1.1 Draw `#studio-transcript` `aria-busy` while `@transcript_reading` holds, in `packages/lagrange_web_kit/lib/lagrange_web/shell/transcript.ex` and `chat.ex`. Verify: "a switch never shows zero turns between the old conversation and the new one" in `test/lagrange_web/shell/live/transcript_pane_test.exs` passes.
- [x] 1.2 Read `retrack/1`'s conversation through the `:transcript_read` task, in `packages/lagrange_web_kit/lib/lagrange_web/shell/live/transcript_pane.ex`. Verify: "a retrack reads the latest run off the view's process" and "a newer track supersedes a retrack's read still in flight" pass.

## 2. Axonn

- [x] 2.1 Take the pin in Axonn, pass `transcript_reading?` to `Chat.chat/1`, and hold the copy in `transcript_copy.js` while `#studio-transcript[aria-busy]`. Verify: the copy journey test sees a non-zero turn count at every sample of a switch, without waiting out the read. {no-behavior: moved to Axonn; the step belongs to Axonn and is tracked there as task 1.2 of its draft change `take-lagrange-pins-for-the-guide-panel-and-the-transcript`; not done here}
