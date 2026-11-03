## Context

The copy hook keeps the old transcript over the new one from the press until the press's `aria-busy` leaves the rail row, which is the reply to `select_conversation`. That reply is the patch from `track/2`. Before the async read it carried the new conversation's turns; now it carries none, and they arrive in a later patch from `landed/3`.

## Decisions

### D1. `aria-busy` on the transcript, not a later `data-transcript-of`

The hook already observes `aria-busy` across the document, so a busy transcript wakes it with no new observer, and the change on its side is one condition: hold while `#studio-transcript[aria-busy]`. `aria-busy` is also what assistive technology reads for a region being filled, and `Chat.frame/1` already uses it for the chat drawn loading.

Rejected: writing `data-transcript-of` only once the read lands. The pane no longer knows the conversation being left once `track/2` returns, so it needs new state for it. The hook would have to observe a second attribute and remember the press it is waiting on, and `ask()`, `capture()` and `transcript_scroll.js` all read `data-transcript-of` as the conversation drawn, which during the read would name one whose turns are gone.

### D2. `retrack/1` takes `track/2`'s task

It calls `start_read/2` where it called the synchronous read, so one `:transcript_read` key carries both. `cancel_async/2` stops the read in flight, and LiveView prunes a result whose ref is no longer the key's current one, so a newer `track/2` or `retrack/1` wins even when the older result is already in the mailbox. `landed/3` calls `c:Host.tracked/1` for both.

## Reuse

- `start_read/2`, `cancel_read/1`, `landed/3` and `land/2`, unchanged.
