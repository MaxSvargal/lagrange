## Why

Incident, 2026-11-13, server dev1@130.17.17.61. At 09:44Z a `mix
host.converge` of the loop host ran, and its probe (`probe-loop.sh`,
`deployment/FR-251`) ran `claude auth status --json` once per Claude
account. At about 09:55Z, ten minutes later, every coder turn on both
loop accounts (dev1 and dev2) ended with the agent CLI stream reporting
not signed in. `Lagrange.Loop.Accounts` placed a `limit_hold` of kind
`none_signed_in` and the runner recorded `harness_fault`, so three loops
ended `failed` with exit 20: RESHER 151 (loop d46dfa1b), the Lagrange
change explain-a-computed-number (loop 0ebe431f) and a rehearsal. The
watch then reports "its loop ... ended failed; the watch does not start
it again" (`Lagrange.Loop.Watch.decide/2`, the `ended` rule), so the
work sat idle until a person restarted it. About twenty minutes later a
one-turn `claude -p` probe passed on both accounts, with and without
`CLAUDE_CONFIG_DIR`: the sign-in loss was transient.

Three behaviours turned a transient loss into dead loops:

- With every account holding a `signed_out` hold, `Accounts.take/4`
  answers `:signed_out` at once and `signed_out/2` returns
  `{:error, text}`. It never waits for the hold to lift and never asks
  the CLI again, although the hold is a timed one (`limit_wait`).
- The turn's `{:error, _}` reaches `Runner.turn_attempt/4`, which
  records `harness_fault`, parks the run with `ask: "harness fault: ..."`
  and returns `:failed`. A harness fault is final for the loop.
- `Watch.decide/2` treats every loop whose newest outcome is `failed` as
  done by hand-off: it will not start it again, whatever the cause.

## What Changes

- **A sign-in loss holds the turn.** When no account the turn may use is
  signed in, the turn waits under the hold until it lifts, then asks the
  CLI again (the next turn on that account is the check). The wait is
  bounded by a ceiling; past it the run parks with an ask that names the
  login command of each account, and the loop does not end `failed`.
- **The wait is visible.** The `limit_hold` event and the inbox notice
  say when the next check is, and the ceiling.
- **The watch restarts a loop that only a harness fault ended**, once the
  fault's hold has lifted, bounded by a restart count; a loop that ended
  for any other reason stays as it is.
- **The sign-in message names the real command.** The fault text says
  `claude /login` per account, not `export CLAUDE_CODE_OAUTH_TOKEN`, which
  is not what a loop account uses.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: a sign-in loss holds a turn (`coding-loop/FR-384`); the watch restarts a loop ended by a harness
  fault alone (`coding-loop/FR-385`).

## Impact

- `lagrange_loop`: `Lagrange.Loop.Accounts` (`take/4`, `signed_out/2`),
  `Lagrange.Loop.LimitHold`, `Lagrange.Loop.Agent.Cli` (the message),
  `Lagrange.Loop.Runner` (the `limit_notify` clause, the park), 
  `Lagrange.Loop.Watch` (`ended/3`, `decide/2`).
- Host: the open question in `design.md` (what signed the CLI out).

## Non-Goals

- Signing in for the person, or storing a token. A loop that still has
  no sign-in at the ceiling asks for the person.
- Retrying a turn that failed for another reason. Only a sign-in loss
  waits.
- Finding the cause of the loss. It is an open question in the design;
  a fix for the cause is its own change.
- Restarting `failed` loops of other causes, or `stalled` ones.

## Assumptions

- The loss is shorter than the ceiling in the common case: the incident
  cleared within about twenty minutes of the failures (a one-turn
  probe passed on both accounts then). The 7200-second ceiling is an
  assumption until measured.
- A hold placed by the loop is the loop's own: `LimitHold.place/4` with
  `by: "loop"`.

## Consumers

- RESHER, Axonn, Reelsberry: no code; their loops stop dying when the
  host loses a sign-in for minutes.

Cost: one wait loop, one ceiling, one watch rule.
Escape hatch: `limit_wait` and the new ceiling are config; a ceiling of
zero keeps today's behaviour.
