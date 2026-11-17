## Context

`Mix.Tasks.Lagrange.Canary` builds each product of `ops/canary.exs` at
the Lagrange commit under test: fetch, `deps.get`, `compile`, then
`usage_rules.sync`, `precommit --all` and `test`. Each step is one
`System.cmd("mix", ...)` with no timeout (`ops/lib/canary.ex:718`), and
the products run side by side under `Task.async_stream` with
`timeout: :infinity` (`ops/lib/canary.ex:105`, `ops/lib/canary.ex:335`).
The run after a push holds a heavy seat through
`Gatehouse.HeavyRun.hold/2` (`ops/lib/canary.ex:192`), so a hang holds the
seat too.

## Evidence

- 2026-11-17, OBSERVED by the orchestrator: an axonn `mix test` in the
  canary sat at 0% CPU for 33 minutes. Axonn is a git product without
  `blocking:` (`ops/canary.exs:5`), so its result could only warn, and
  the gate still waited for it.
- `ops/lib/canary.ex:105` and `ops/lib/canary.ex:335`: both waits are
  `timeout: :infinity`.
- `ops/lib/canary.ex:719`: the step is `System.cmd` with no deadline and
  no process group, so even a task timeout would leave the `mix` process
  and its BEAM children running.

## Goals / Non-Goals

**Goals:** a hung product costs the gate at most its deadline; its process
tree does not outlive the canary; the warning says which product and step.

**Non-Goals:** retries, a deadline per step, or a deadline on fetch alone.

## Decisions

### D1. One deadline per product, set in `ops/canary.exs`

`timeout:` is minutes for the whole product (fetch to last check), with a
default of 20. A per-step deadline needs a number per step per product,
and the measured case is one step hanging; a product total covers it with
one number. The default is below the 33 minutes observed and is not yet
measured against the slowest healthy product; task 1.1 reads the product
times of the last canary runs and raises the default if one is close.
The canary prints the deadline it used for each product.

### D2. End the process group, not the task

Each step runs in its own process group under the remaining time of the
product's deadline. On expiry the canary sends TERM to the group, waits a
grace of 10 seconds, then KILL, through `Gatehouse.Signal` (the one way
the platform signals a process group). The result is
`%{status: :fail, step: STEP, output: OUTPUT <> "timed out after N min"}`
plus the warning line `canary: PRODUCT timed out in STEP after N min;
its process group was ended`.

### D3. The blocking rule is unchanged

`outcome/3` already turns a blocking failure into an error and a
non-blocking one into a warning. A timeout is a failure with a step, so
it flows through the same rule. No new status.

## Reuse

- `Gatehouse.Mutation.Runner.mix_test/6`
  (`packages/gatehouse/lib/gatehouse/mutation/runner.ex:258`): runs `mix
  test` in its own process group and ends the group on a timeout, TERM
  then KILL. Adopted in shape: its group wrapper is lifted into a function
  both callers use, since the canary runs every `mix` step, not only
  `test`. Not adopted as is: it is keyed to `MUTATION_PIDFILE` and to
  test files.
- `Gatehouse.Signal` (`packages/gatehouse/lib/gatehouse/signal.ex:3`):
  adopted for the signal itself; it carries the Ubuntu `kill -TERM -PGID`
  fix.
- `MuonTrap.cmd/3` with `:timeout` (vendored in `packages/vendor/muontrap`):
  not adopted. Its docs say that without cgroups OS processes can escape,
  and the Mac seat has no cgroups; the children of `mix test` are the
  case this change exists for.
- `Task.async_stream` `:timeout` with `on_timeout: :kill_task`: not
  adopted alone. It ends the Elixir task and leaves the OS processes.

## Enforcement

`gates/FR-025/S1` runs the canary against a fixture product whose `test`
step blocks, with a deadline of a few seconds, and asserts the warning,
the failed result and that no process of the fixture's group remains.
`S2` asserts a blocking product's timeout fails the step. `S3` asserts the
default deadline is used and printed when `timeout:` is absent.

## Risks / Trade-offs

- A slow but healthy product hits its deadline: it shows as a warning
  with its step and minutes, and `ops/canary.exs` raises its `timeout:`.
- A product that spawns a process outside its group (`setsid` inside its
  own test) survives the KILL; the canary reports the group as ended and
  the stray process is that product's defect.

## Open Questions

- The default deadline. Options: 15, 20 or 30 minutes. Pick 20 (D1).
