## Why

On 2026-11-13 two red gates sat on the loop host for about 7 hours before
anyone saw them: the host was idle, nothing announced the verdicts, and the
orchestrator learned of them only when it next asked. The orchestrator's
reaction to a verdict is still hand work. The failure catalog of 2026-11-13
counts 68 hand-written `systemd-run` chains in 14 sessions, 143 waits on an
exit file and 704 until-sleep loops (kind 1), 31 loops restarted by hand
(kind 8) and 5 red runs that were load flakes rerun by hand (kind 10, for
example decision row 714: "RESHER prepush dbeb351 failed 6 ... timeouts at
load 63"). Each red result is read by a person or an agent, sorted by eye
into "load", "host", or "code", and then acted on by a hand command.

`lagrange-green` writes `lagrange-green-failed` and stops: nothing reads it
until `Lagrange.Loop.Status` is asked (`status.ex:57-63`). `lagrange-prepush`
writes `prepush-SHORT.exit` and stops. The verdicts exist; no one is told,
and no rule acts on them.

## What Changes

- **One host verdict stream** (`deployment/FR-359`). `lagrange-prepush`,
  `lagrange-green` (every tier it runs, the nightly full tier included),
  the host's rehearsal runs, `lagrange-serve` and a loop unit that exits
  with a failure each append one row per finished run to one stream on the
  host. A run that never wrote its row (host reboot, a killed unit) is
  written as `lost` at the next boot. `lagrange-verdicts --follow` prints
  rows as they land, so the orchestrator subscribes instead of polling.
- **Each red row is classified** (`coding-loop/FR-354`) as `load`, `env` or
  `code` from evidence in the row: timeout failures at a load above the
  host's turns, a missing-input exit, or anything else.
- **Each class has a rule** (`coding-loop/FR-355`): a `load` red reruns only
  its failed steps once under the heavy-run queue; an `env` red sets a hold
  naming the missing input and its repair command; a `code` red opens an
  inbox item and starts a fix lane. A second red after a rerun is `code`.
- **An idle-red alarm** (`coding-loop/FR-356`): a red row with no queued,
  running or fix work for 15 minutes, or an orchestrator ask open as long
  (draft `answer-the-loops-repeated-asks-by-rule`), alerts through the
  host's alert channel once per key, again each hour, and a reactor that
  stops answering trips a dead-man check.

## Non-Goals

- Changing what any gate checks or how it decides red. The rows record
  verdicts; the gates stay as they are.
- A quarantine policy. The flake ledger and owned quarantines are
  `keep-one-flake-ledger-and-owned-quarantines` (`testing/FR-1083` to
  `FR-1085`); this change writes into that ledger.
- Restarting a crashed loop. That is `restart-a-loop-that-crashed-on-the-platform`
  (`coding-loop/FR-324` to `FR-326`); its crash class feeds this stream.
- Merging or landing a fix; the fix lane hands back like any lane.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-359` (the host verdict stream).
- `coding-loop`: `coding-loop/FR-354` (classification), `coding-loop/FR-355`
  (the rule per class), `coding-loop/FR-356` (the idle-red alarm).

## Impact

- lagrange_host: a `lagrange-verdict` writer and `lagrange-verdicts` reader
  installed by the `loop_host` role, a boot unit that writes `lost` rows,
  and calls from `lagrange-prepush`, `lagrange-green` and `lagrange-serve`.
- lagrange_loop: a reactor started by a systemd path unit on the stream,
  `Lagrange.Loop.Inbox` items and holds, and the alarm through the
  product's `on_wait` command and the alerting role's send.
- gatehouse: the reactor writes the flake rows of `testing/FR-1083` and
  reruns failed steps through `mix gatehouse.step` under
  `mix gatehouse.heavy`.
- Depends on `queue-heavy-runs-and-wait-on-them-by-id` for the rerun turn
  and on `report-every-failure-in-one-run` (`gates/FR-019`, `FR-020`) for
  the list of failed steps.
