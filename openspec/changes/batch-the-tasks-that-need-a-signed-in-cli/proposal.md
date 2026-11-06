## Why

Attended integration tasks need the real agent CLI, signed in, on the
machine that runs them: the `:integration_cli` tier (`mix test.live`
with `LAGRANGE_INTEGRATION_CLI=1`) drives `claude` itself. A lane learns
that the CLI is not signed in only when such a task fails minutes into
its run, and the person learns it from a failed lane, one task at a
time. Nothing reports the sign-in before work starts, and the person
queue shows these tasks as generic external actions mixed with
approvals, with no way to see "do these together, at the machine".

MEASURED 2026-11-06 on the dev machine (14 cores): `claude auth status
--json` with no token in the environment exits 1 with `"loggedIn":
false` and `"authMethod": "none"` in 231 to 273 ms over 4 runs. The
check is cheap enough to run before every loop start.

## What Changes

- `mix lagrange.loop doctor` reports, without starting a change, each
  start precondition `Lagrange.Loop.Preflight` checks that needs no
  change (base ref, tools on `PATH`, forbidden environment, the loop's
  database) and the agent CLI's sign-in, one line each, and exits
  non-zero when any fails.
- `mix lagrange.loop run` refuses to start a change with an unticked
  task that needs the signed-in CLI while the CLI is not signed in,
  naming the tasks.
- The person queue gets a `machine` item type: unticked tasks marked
  `{person: machine}` or whose text runs `mix test.live` or sets
  `LAGRANGE_INTEGRATION_CLI`. They are listed together, with the
  doctor's last sign-in result, so the person does them in one sitting.

## Non-Goals

- Signing in for the person, or storing a token. The doctor reads the
  CLI's own status and says what to run.
- Other agent CLIs' auth. The check is behind the agent adapter; only
  `Lagrange.Loop.Agent.Cli` (`claude`) implements it here.
- Docker and browser tiers. Docker gets its own precondition in
  `check-docker-before-the-docker-tier`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-148`.
- `verification`: adds `verification/FR-1110`.

## Impact

- `lagrange_loop`: `Mix.Tasks.Lagrange.Loop` (`doctor`),
  `Lagrange.Loop.Preflight` (the change-free checks as a function of
  their own, and the sign-in check), `Lagrange.Loop.Agent` (an optional
  `auth_status/1` callback), `Lagrange.Loop.Agent.Cli`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.PersonQueue` (`machine`).

## Consumers

- Axonn, Reelsberry, RESHER: run `mix lagrange.loop doctor` before a
  session of attended work; their queue lists machine tasks together.
  Cost: none in code.
