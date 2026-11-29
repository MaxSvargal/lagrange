## Context

`coding-loop/FR-777` gives the coder four blocker kinds and a list of
things that are never blockers. A dev server, a dev database, an `.env`
and a browser session read as `missing_machine`, which asks a person.
This change moves them to the never-a-blocker list and teaches the
runner's check of `coding-loop/FR-780` to send such a note back once.

## Evidence

- Reported by the orchestrator, 2026-11-29: Axonn loop item `b91ea287`
  parked `publish-managed-sites-without-a-coder` 5.1 with "no dev
  Postgres on 5434, no .env" on 217.
- MEASURED 2026-11-29 from `origin/main` (`77d2f46e33`): the prompt's
  blocker sentence is `packages/lagrange_loop/lib/lagrange/loop/prompt.ex:19`; the runner
  parks a blocked outcome at `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2733`.

## Decisions

### D1. The sentence (`coding-loop/FR-1551`)

Added to the opening paragraph after sentence 4 of
`tell-the-coder-what-is-not-a-blocker` D1, and to the loop branch of
`lagrange-lane-protocol` under "Stop and escalate":

"A task that asks to verify on a dev server, against a dev database,
with an `.env` or in a browser is done by a test that drives the same
path the dev server would (a LiveView or ConnCase test with fakes for
model calls, a browser journey only for a core flow): write it, run it,
record it and its result in the task, and tick the task; a missing dev
server, dev database, `.env` or browser is never `missing_machine`."

### D2. The check (`coding-loop/FR-1551`)

Rule 2b of `coding-loop/FR-780` D4, after the queued-gate rule: `kind`
`missing_machine` or `needs_person` and `evidence` matching the dev
words (`dev server`, `dev database`, `dev db`, `.env`, `phx.server`,
`localhost:4`, `5434`, `browser`): resume once with the sentence of D1.
A second such note parks as today, its ask carrying the kind.

## Risks

- A task that truly needs a browser feature a headless test cannot
  reach parks on its second note, as today.
