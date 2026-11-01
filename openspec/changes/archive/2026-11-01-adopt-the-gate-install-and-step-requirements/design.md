## Context

Both requirements were written in the product against code that lives in
`packages/gatehouse`. Each was checked against this repository on 2026-11-01.

## Decisions

- **Ids stay.** `verification/FR-081` and `FR-082` are free here.
- **One test per key.** The gate rejects two tests on one scenario key, so only
  the test that states a scenario carries it.

### What the code holds

| Requirement | State | Where |
|---|---|---|
| `verification/FR-081` | implemented | `Mix.Tasks.Gatehouse.Install`, and `packages/gatehouse_openspec/lib/mix/tasks/gatehouse_openspec.install.ex` for the OpenSpec checks |
| `verification/FR-082` | implemented | `Gatehouse.StepRun`, `Mix.Tasks.Gatehouse.Step`, `packages/gatehouse/priv/runners/` |

### Scenario links

Paths are under `packages/gatehouse/test/`.

| Scenarios | Test |
|---|---|
| `verification/FR-081/S1`, `S2` | `mix/tasks/gatehouse_install_test.exs`, one test; tagged `:scratch_project`, so it runs only when scratch projects are enabled and needs `phx_new` |
| `verification/FR-082/S1`, `S2` | `gatehouse/step_run_test.exs` |
| `verification/FR-082/S3` | `gatehouse/runners_test.exs`, see below |

### `FR-082/S3` has never run under real lefthook

Its test carries `:lefthook`, and `test/test_helper.exs` excludes that tag when
the binary is missing, as it is on the machine this was adopted from. It also
carries `:scratch_project`. The key records what the test states; no run of it
has passed. The neighbouring test runs the shipped format command directly, and
another reads each shipped config for every default step, but neither runs a hook.

On 2026-11-01, with scratch projects enabled, the `FR-081` test and the format
command test passed. The `FR-082/S3` test failed with `:enoent` on `lefthook`,
before reaching any hook, so it says nothing about the shipped config.

## Reuse record

`Gatehouse.StepRun`, `Gatehouse.Steps`, `Mix.Tasks.Gatehouse.Install` and
`Mix.Tasks.GatehouseOpenspec.Install`: all existing, none changed.

## Enforcement

`mix openspec.check`: scenario links and the obligation lock.
