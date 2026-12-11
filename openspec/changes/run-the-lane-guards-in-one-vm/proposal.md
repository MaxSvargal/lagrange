## Why

Owner 2026-12-11: cut the load of the checks so the loops take more tasks at once. Of the static steps of RESHER lane commits, the two lane guards of `testing/FR-2064` cost the most. The `pre-commit` hook and the plugin's `precommit.sh` run them as two `mix gatehouse.step` runs. Each run re-runs itself in the gate environment through `Gatehouse.Gates.in_gate_env/4`, so one lane commit boots four BEAMs and loads the project four times to run two `git diff` readers. The specs say which guards run (`testing/FR-2064`, `testing/FR-1033`) and nothing about how many runs they take.

## Evidence

MEASURED 2026-12-11 by the owner on 178 (64 vCPU, steal 21-23%, about 49 effective cores), 12 `top` samples by work class: tests about 19 cores; the static steps of RESHER lane precommits about 10 cores (`readonly` 2.35, `test_integrity` 2.0, the precommit driver 1.7, `openspec` 1.1, `gettext` 0.8, `source_rules` 0.7, `task_ledger` 0.65, kit inventory 0.5); the loop service about 4 cores.

## What Changes

- **The lane guards run in one `mix gatehouse.step` (`testing/FR-2170`).** `mix gatehouse.step readonly,test_integrity` runs both steps in one VM, prints each step's report as before and exits 1 when either blocks. The hook and `precommit.sh` call it once and name each guard that blocked.

## Non-Goals

- What either guard checks, or its verdict (`verification/FR-1002`, `verification/FR-1003`).
- The environment re-run of `in_gate_env/4`: the verdict comes from the gate environment as before.
- The RESHER `mix precommit` alias and its own steps.

## Impact

`packages/gatehouse` (`Gatehouse.StepRun`, `priv/githooks/pre-commit`), `packages/gatehouse_openspec` (`priv/claude_plugin/scripts/precommit.sh`).
