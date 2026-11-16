## Why

The orchestrator today is a chat session that acts only when someone wakes
it. On 2026-11-13 two red gates waited about 7 hours on an idle host, and
about 40 orchestrator asks waited in the inbox while only 3 loops ran on a
host with 32 turns (draft `answer-the-loops-repeated-asks-by-rule`). The
owner's standing permissions of 2026-11-06 (`~/.claude/standing-permissions.md`)
already say what an orchestrator may do alone: archive finished changes,
approve tooling drafts, tighten gate configuration, push Lagrange main after
a green prepush, release to staging. They are prose that each session reads;
nothing on the host can act on them, and nothing enforces their limits.

The drafts `act-on-every-red-verdict-at-once` and
`answer-the-loops-repeated-asks-by-rule` act by fixed rules. What is left
needs a decision inside the owner's grants: an overflow ask, landing a green
batch, converging a host, deploying staging. That work needs an actor on the
host that never sleeps and cannot step outside the grants.

## What Changes

- **A steward on the loop host acts only by a policy file**
  (`coding-loop/FR-365`). It reads the verdict stream, and for each row or
  ask picks an action the policy allows: answer an ask of a listed shape,
  rerun, land a green batch, converge a host whose `--check` diff touches
  only listed roles, deploy a green main to staging. Each action leaves an
  audit row in the decision log, written by the runner.
- **Its own identity, no self-approval** (`coding-loop/FR-366`). It runs as
  its own host account with its own key, signs `Acted-By: steward`, holds no
  production credential, and never approves, lands or deploys a change whose
  commits it authored.
- **A budget and a kill switch** (`coding-loop/FR-367`): turns and tokens per
  day, a timeout per action, a stop when the same action repeats with no
  change of state, and `mix lagrange.loop pause --steward`, checked before
  every action.
- **Escalation as one digest** (`coding-loop/FR-368`). Anything outside the
  policy, and anything on a fixed list the policy cannot widen (product
  behaviour, money, stock, tenants, security, production, loosening a guard,
  approving its own work), goes into one digest item for the person,
  updated in place, not one item per event.
- **Three new figures in `mix lagrange.loop metrics`** (`coding-loop/FR-369`):
  asks per day and their age, minutes the host sat idle with a red verdict,
  and the share of runs that closed with no person or orchestrator touch.
- **One verdict waiter per batch chain** (`coding-loop/FR-439`, amended
  2026-11-14). A runner process, not a model turn, follows every batch of a
  chain; the orchestrator or person is woken only on a red no rule handles,
  an ask outside the policy, or once when the whole chain is green. On
  2026-11-14 the orchestrator woke by hand three times in one batch chain
  for events a rule or the policy could have taken.
- **Wake cost in `metrics`** (`coding-loop/FR-369`, amended). The same
  requirement shows the orchestrator session's wake-ups per day and the
  tokens per wake from `Lagrange.Loop.Spend`, with a weekly target that falls.

## Non-Goals

- Widening any grant. The policy file is the owner's grants as data; a new
  permission still comes only from the owner.
- Production. No action of the steward reaches a production host.
- Replacing the gates or the reviewer. The steward acts on their verdicts.
- Writing product code; a fix lane it starts is a lane like any other.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-365` to `FR-369` (`FR-369` amended), and `coding-loop/FR-439` (added).

## Metric

- Orchestrator wake-ups per day (`metrics`, `coding-loop/FR-369`): not yet
  measured; the first week records the baseline (task 3.3, `MEASURED
  <date>`); target: each ISO week below the week before until the policy's
  floor, falsified by a week that is not lower (`coding-loop/FR-369/S3`).
- Tokens per wake, median and largest, from `Lagrange.Loop.Spend`: same
  record, same target and falsifier.
- Wakes in a chain of N green batches: 3 manual wakes in one chain on
  2026-11-14; target 1 (`coding-loop/FR-439/S1`).

## Impact

- lagrange_loop: a steward module and its `mix lagrange.loop steward` entry,
  `pause --steward` and `resume --steward`, the policy reader, the digest
  item in `Lagrange.Loop.Inbox`, and three figures in `metrics`
  (`coding-loop/FR-275`).
- lagrange_host: a `lagrange-steward` account and unit in the `loop_host`
  role, with no production key and a path unit on the verdict stream.
- Depends on `act-on-every-red-verdict-at-once`,
  `answer-the-loops-repeated-asks-by-rule`, `land-a-batch-in-one-command`
  and `prove-and-stage-a-products-main-on-the-platform` for the actions it
  calls.
