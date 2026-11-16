## Context

See proposal.md, Why. One steward pass (`Lagrange.Loop.Steward.pass/1`)
reads the hold, the policy, the stream and the state, builds the queue of
policy entry and trigger pairs, and runs `consider/3` on each: the hold and
the caps, the thrash check, the fixed deny list, the author check and the
action's own check. The checks are reads, except two that call the actions
module: `converge_check/2` (read only by the `Lagrange.Loop.Steward.Actions`
contract) and `choose/3` (a model turn) inside an answer with options. What
writes is in three places: `act/7` (decision and stream rows, the verb,
`save!`), `escalated/7` (a digest entry, `save!`), and the policy error
branch of `run_pass/1` (a digest entry).

## Goals / Non-Goals

**Goals:** the shadow pass and the act pass decide by one code path, so the
shadow is evidence about the act pass; a missed branch in the runner still
reaches no verb.

**Non-Goals:** a planner separate from the pass; a shadow flag in the
policy file; counting a shadow's model tokens against the day's caps.

## Decisions

- **D1. Shadow is a mode of the same pass.** `pass(shadow: true)` runs the
  same `consider/3` and `check/3`; the shadow branches only where the pass
  writes: in place of `act/7` it records the decision, in place of
  `escalated/7` and the policy error's digest entry it records the
  escalation it would make, and it never calls `save!`. *Alternative:* a
  planner module that walks the policy and repeats the checks. Rejected:
  a copy of the checks proves nothing about the pass that acts, and drifts
  from it.
- **D2. Two locks on the verbs.** In shadow the context's actions module is
  `Lagrange.Loop.Steward.Shadow`, an `Actions` implementation that wraps
  the real one: `choose/3` and `converge_check/2` delegate to it, and each
  verb that changes something (`land`, `rerun`, `deploy`, `approve`,
  `answer`, `converge`) returns `{:ok, %{command: text, result: "shadow"}}`
  without calling it. The command text comes from the wrapped module's
  optional `command/3` callback (`verb`, trigger, context), which
  `HostActions` implements and its own verbs use, so the shadow names the
  command the act pass runs; a module without it gets `"<verb> on <trigger
  id>"`. A new verb added to the behaviour without a `Shadow` clause is a
  compile warning, which `mix precommit` fails. Enforcement: the runner and
  the wrapper, graded by a recording fake actions module and a byte
  snapshot of the root, the stream, the state and the inbox.
- **D3. In-pass state in memory.** The shadow carries the pass's state as an
  act pass would, unsaved: a would-be action marks its key done for later
  candidates, and a model pick's usage counts against the caps, so the
  shadow of a pass that would stop at its cap shows the stop. The model's
  tokens are printed in the record and never reach the state file.
- **D4. Records.** One line per candidate on standard output:
  `shadow ENTRY on TRIGGER: OUTCOME; command: COMMAND; why: WHY`. One
  decision-log row in the `decisions.tsv` columns: session `steward`, what
  `shadow <action>: <outcome>`, why `trigger X; policy entry Y; <why>`,
  evidence `shadow: true; nothing ran; Acted-By: steward`, undo `nothing
  ran`. No stream row: `metrics` (`coding-loop/FR-369`) and the chain waiter
  (`coding-loop/FR-439`) read steward rows of the stream, and a shadow row
  there would count as steward activity. This is the approved change's
  migration plan (decision rows with `shadow: true`, acts on nothing). A
  candidate already done is recorded as a skip naming the earlier result.
  A policy that does not parse is one record: it allows nothing, and the
  error.
- **D5. The hold.** A held steward's act pass takes nothing, so a shadow
  that stopped at the hold would show nothing. The shadow's first record
  names the hold (who, why, since), then it decides every candidate as if
  the hold were lifted. It never lifts the hold. The owner can pause the
  steward between the shadow pass and the act pass and still see the
  shadow.
- **D6. The flag.** `mix lagrange.loop steward --dry-run [--policy PATH]
  [--log PATH]`; the task already parses `dry_run` for `run` and `gc`. The
  closing line counts the records: would act, would escalate, skipped,
  and says nothing ran.

## Edge cases

- **A verb that would fail:** the shadow does not run it, so it records the
  call, not a result; the act pass may still fail it.
- **The model fails or picks outside the options:** recorded as the
  escalation or failure the act pass would make; no digest entry.
- **No candidates:** one closing line with zero counts.
- **Decision log not writable** (a person's account on the host): the
  records still print; `--log PATH` writes them elsewhere.

## Reuse record

- `Lagrange.Loop.Steward.pass/1`, `consider/3` and `check/3`: reused as the
  shadow's decision path (D1), not copied.
- `Lagrange.Loop.Steward.Actions`: the shadow wrapper implements it (D2).
- `Lagrange.Loop.Steward.Audit`: its columns and its mark for the shadow row;
  its stream append is not used (D4).
- `Lagrange.Loop.Test.StewardFake` and `Lagrange.Loop.Test.StewardCase`: the
  recording verbs and fixtures of the steward tests, reused by the shadow
  tests.
- The `dry_run` switch of `mix lagrange.loop` (`run --dry-run`,
  `gc --dry-run`): the same flag name.
- Considered and not used: `Lagrange.Loop.Steward.Digest` with a no-op
  notify, since that still writes the inbox.

## Risks / Trade-offs

- [The model pick spends real tokens outside the caps] -> one pass, by
  hand; the record prints the usage.
- [A converge `--check` reaches the host] -> it is read only by the
  `Actions` contract; `HostActions.converge_check/2` returns an error today,
  which the shadow records as the escalation it would make.
- [The shadow and the act pass see different rows] -> the act pass reads
  the stream again; the shadow is evidence for the rows it read, named in
  each record.

## Migration Plan

Run one shadow pass on the staging loop host as the steward's account with
the host's policy (task 2.2), read the records, then run one act pass with
`mix lagrange.loop steward`. Rollback: none needed; the shadow writes only
decision-log rows marked shadow.
