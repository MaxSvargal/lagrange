## Why

The approved change `steward-the-loop-host-by-a-written-policy` plans to
turn the steward on after seven days in shadow on staging (task 3.2,
`openspec/changes/steward-the-loop-host-by-a-written-policy/tasks.md:47`;
migration plan,
`openspec/changes/steward-the-loop-host-by-a-written-policy/design.md:105-107`).
On 2026-11-16 the owner replaced the seven days by one shadow pass followed
by one act pass. The steward has no shadow to run: `mix lagrange.loop
steward` takes only `--policy` and `--log`
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:703-704`), and every
pass that decides also acts. Its act step writes decision rows and stream
rows, calls the verb and saves the state
(`packages/lagrange_loop/lib/lagrange/loop/steward.ex:251-284`), and each
escalation adds a digest entry and saves the state
(`packages/lagrange_loop/lib/lagrange/loop/steward.ex:306-313`). So the only
way to see what the steward would do today is to let it do it.

## What Changes

- **A shadow pass** (`coding-loop/FR-497`). `mix lagrange.loop steward
  --dry-run` reads the policy, the verdict stream, the steward's state and
  its hold as a pass does, and decides each policy entry and trigger by the
  same checks, the model's pick of a listed option included.
- **A record per decision.** For each entry and trigger it prints, and
  writes as a decision-log row marked shadow, the entry, the trigger row,
  the outcome (the action and the option picked, an escalation and its
  kind, or a skip), the command it would run, and why.
- **Nothing acts.** A shadow pass runs no land, rerun, deploy, approve,
  answer or converge, saves no state, appends no verdict-stream row, adds
  no digest entry and sends no alert. A later act pass finds the same
  triggers untaken.

## Non-Goals

- Editing the approved change. Its task 3.2 is met by task 2.2 here; ticking
  it with a pointer to this change is the orchestrator's edit.
- A shadow that runs for days or on a timer. One pass, run by hand.
- Turning actions on. The act pass after the shadow pass is the existing
  `mix lagrange.loop steward`, unchanged.
- Faking the read-only checks. The model pick and a converge's `--check`
  run as in an act pass; only verbs that change something are held back.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-497` (added).

## Metric

- Shadow time before the first act pass: 7 days planned (task 3.2 of
  `steward-the-loop-host-by-a-written-policy`); target one pass, read from
  the record of task 2.2.
- Verbs run, state bytes changed and digest entries added by a shadow pass:
  target 0, falsified by one (`coding-loop/FR-497/S2`).

## Impact

- lagrange_loop: a shadow mode of `Lagrange.Loop.Steward.pass/1`, a
  shadow `Lagrange.Loop.Steward.Actions` wrapper, the command text of
  `Lagrange.Loop.Steward.HostActions`, a shadow row in
  `Lagrange.Loop.Steward.Audit`, and `--dry-run` on `mix lagrange.loop
  steward`.
- Depends on `steward-the-loop-host-by-a-written-policy` for the steward
  it shadows.
