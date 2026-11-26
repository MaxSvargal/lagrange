## Context

`Staging.prepush/3` (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:283-295`)
reads the `Gatehouse.Verdicts` row of the head's tree: `ok` passes, any other
status waits, and no row grades the head once in the scratch worktree and
records the verdict. The steward (`packages/lagrange_loop/lib/lagrange/loop/steward.ex:1-20`)
acts on rows of the host stream by a policy file; its actions are `answer
rerun land converge deploy approve` (`packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex:12`)
and none starts a coder run on a red head.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only through dev1's files, lane
rsmainred-1125 (`~/orch/rsmainred-1125.md`, sections 1, 2 and 6):

- Main 2db917e6 (tree 0d019b43): the `prepush` verdict recorded
  2026-11-24T23:02:26Z failed in lane `browser` on one test that failed alone
  and passed in the loop's own `green-full` run of the same head
  (06:12 to 09:12, exit 124). Staging logged "staging waits: prepush failed on
  2db917e64013's tree" every 5 minutes for the rest of 2026-11-25.
- The staging store holds 24 failed and 2 ok `prepush` verdicts for RESHER;
  the last ok is 12cb1111 (2026-11-17T00:23Z).
- Three `red_base` asks reached the person in the audit and were answered by
  hand; no run started on its own.
- On `origin/main` of Lagrange the run start refuses nothing over a red base
  (`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:11-13`, `coding-loop/FR-032`),
  and `Health` only opens the `red_base` item
  (`packages/lagrange_loop/lib/lagrange/loop/health.ex:95-115`).

## Decisions

### D1 The repair is a steward action

The steward already carries the owner's grant, the kill switch, the budget,
the author check and the audit rows (`coding-loop/FR-365` to `FR-368`). A repair
spends coder turns, so it goes through them and is allowed per repository by a
policy entry, not by code that every loop runs.

### D2 Staging feeds the stream

The steward and the reactor read the stream, and staging's verdicts are not in
it. Appending a row per recorded verdict (same fields as a `lagrange-prepush`
row, `run` `prepush:SHA:staging`) is the smallest link; the reactor's `code` rule
for the same commit and gate is satisfied by the repair's key, so no second lane
starts.

### D3 Regrade the failed steps once before any repair

A flake is the common case here (the same test passed in the next run of the
same head). The regrade runs only the failed steps, in the scratch worktree,
through the heavy-run queue, and its result replaces the tree's verdict: a pass
records `ok` and one flake row, a failure records the second `failed`. It runs
once per tree; a second failed row of the same tree opens the repair.

### D4 One repair per head, bounded by the policy

The repair's key is `repair:<head>`. A repair open for the key blocks another;
`attempts` (default 2) counts the repair runs that ended red for the head; the
last red escalates to one orchestrator item through the steward digest. A new
head closes the old key, so nothing repairs a head that is no longer main.

### D5 Declared a fix

The repair branch is enqueued `--fixes <head>`, the declaration
`block-the-next-landing-on-a-red-full-run` (`gates/FR-011`) lets through a
blocked queue. Until that change is built the declaration is recorded in the
run's events and the branch name, and the repair lands as any lane.

## Risks / Trade-offs

- A coder may "fix" a flake by loosening the test. The repair task text forbids
  changing an assertion or a timeout and the run's finish gate keeps the
  test-integrity step, which refuses a weakened test.
- The steward budget can be spent by repeated reds; `attempts` and the caps of
  the policy file bound it.
