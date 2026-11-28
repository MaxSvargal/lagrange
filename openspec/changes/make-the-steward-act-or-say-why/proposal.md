## Why

The loop host's steward (`coding-loop/FR-365`) has acted 613 times since
2026-11-19 and every result is `failed: no model runner for the steward on
this host` (design.md, Evidence). The host policy's two `answer` entries
list `options:`, so each answer asks `HostActions.choose/3`, which is a
stub (`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:79`).
The steward finds that out on every trigger, three times each
(`packages/lagrange_loop/lib/lagrange/loop/steward/budget.ex:12`), every
five minutes, and writes two decision rows each time: 198 asks, 1226 rows,
no answer.

Three more gaps show in the same log:

- No row names repository `resher`, though the policy names it four times
  and the RESHER loop holds 100+ asks. Main's pass reads only the rows of
  the checkout it runs in (`packages/lagrange_loop/lib/lagrange/loop/steward.ex:245`).
  `coding-loop/FR-620` (`pass-every-repository-the-steward-policy-names`)
  adds the other repositories, and escalates once when the steward has no
  checkout of one; nothing says why a repository the host's loops serve
  gets no pass when the policy names none of its entries.
- A trigger that fails is tried again on the next pass until the thrash
  rule stops it, and the next trigger of the same entry fails the same way
  from the start.
- A pass started by hand from an account that cannot write the decision
  log crashed in `Audit.row/5` after it had decided to act
  (`packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex:90`).

## What Changes

- **An entry the host cannot run is refused when the policy loads
  (`coding-loop/FR-1612`).** The actions module names the verbs its host
  lacks; an `answer` entry with `options:` and no `answer:` needs
  `choose`. Such an entry is left out of the pass, takes no trigger and writes no decision row; its refusal is one
  digest entry a day and every shadow pass (`--dry-run`) lists it.
- **An entry that keeps failing backs off (`coding-loop/FR-1613`).** When
  one entry's action fails with the same reason on three triggers in a row,
  the entry takes no trigger for 15 minutes, doubling after each probe that
  fails the same way, up to 16 hours, with one digest entry naming the
  reason; a success ends the backoff.
- **Every repository of the stream has a pass or a reason
  (`coding-loop/FR-1614`).** A run that finds rows of a repository no
  policy entry names escalates it once a day in the home digest.
- **A pass refuses up front when it cannot write its audit
  (`coding-loop/FR-1615`).** Before it reads the policy, a non-shadow run
  checks that it can write the decision log, the state file and the stream;
  if not, it decides nothing and `mix lagrange.loop steward` exits 1 naming
  the path.

## Non-Goals

- A model runner for the steward. The owner's rule answers come from
  `answer:` texts in the host policy, set by the `loop_host` role.
- The steward's retry of machine parks (`coding-loop/FR-793`, `FR-794`)
  and the standing setting (`coding-loop/FR-469`, `FR-470`), each its own
  change.
- The steward's checkout of `resher` on the host (`coding-loop/FR-624`,
  task 3.1 of `pass-every-repository-the-steward-policy-names`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1612` to `coding-loop/FR-1615`.

## Metric

- Failed steward actions per day: 613 over 2026-11-19 to 2026-11-28, all
  one reason. Target 0 for that reason after landing.
- Decision rows per ask: 6.2 (1226 rows over 198 asks). Target at most 2
  for an action that ran.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Steward`, `Lagrange.Loop.Steward.Actions`
  (an optional `lacks/1` callback), `Lagrange.Loop.Steward.HostActions`,
  the test fake `Lagrange.Loop.Test.StewardFake`, and the `steward` command
  of `mix lagrange.loop`.
- No resource, attribute or migration. No host file.
