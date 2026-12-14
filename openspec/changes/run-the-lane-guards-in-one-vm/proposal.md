## Why

Owner 2026-12-11: cut the load of the checks so the loops take more tasks at once. Of the static steps of RESHER lane commits, the two lane guards of `testing/FR-2064` cost the most (`## Evidence`). The `pre-commit` hook and the plugin's `precommit.sh` run them as two `mix gatehouse.step` runs. Each run boots a VM in `dev` whose only job is to re-run itself in the gate environment through `Gatehouse.Gates.in_gate_env/4`. So one lane commit boots four VMs for the guards, and each loads the project and runs RESHER's `gatehouse.step` alias (`compile`, then the task). The guards themselves are a few `git` reads. The specs say which guards run (`testing/FR-2064`, `testing/FR-1033`) and nothing about how many VMs they take.

## Evidence

MEASURED 2026-12-11 by the owner on 178 (64 vCPU, steal 21-23%, about 49 effective cores), 12 `top` samples by work class: tests about 19 cores; the static steps of RESHER lane precommits about 10 cores (`readonly` 2.35, `test_integrity` 2.0, the precommit driver 1.7, `openspec` 1.1, `gettext` 0.8, `source_rules` 0.7, `task_ledger` 0.65, kit inventory 0.5); the loop service about 4 cores.

MEASURED 2026-12-11 on 178 (load 77-128), on a copy of the RESHER loop checkout (d800e8e36, 9288 files, warm `dev` and `test` builds, the real `mix`, not the seat shim), a lane branch three files ahead of `main`. CPU is user+sys of every process the run starts, sampled from `/proc` every 50 ms; medians of three interleaved runs.

| What | CPU s | Wall s | BEAMs |
|---|---|---|---|
| Whole `pre-commit` hook of an agent's lane commit, before | 91.6 | 93.7 | 6 |
| The same, after (`gate_env` recorded) | 42.6 | 39.8 | 3 |
| The same, after, first commit of a clone (no record yet) | 54.5 | 51.8 | 4 |
| `gatehouse.step` parent VM in `dev` alone (the re-run stubbed) | 9.1 | 10 | 1 |
| Child VM in `test`: `readonly` | 28.7 | 23 | 1 |
| Child VM in `test`: `test_integrity` | 31.8 | 27 | 1 |
| Child VM in `test`: `readonly,test_integrity` | 31.9 | 28 | 1 |

Files the guard runs open (`strace -f`, `openat` calls, one run each): before, `readonly` 42,748 and `test_integrity` 38,058, together 80,806 over 4 BEAMs and 80 `git` calls; after, `readonly,test_integrity` started in `test` 38,793 over 1 BEAM and 42 `git` calls.

Where the time goes, from an `execve` timeline of one run: the parent VM spends its time on RESHER's `compile` in `dev` before it re-runs, the child spends most of its time on the same `compile` check in `test`, and the two guards then take a few seconds of `git` (`git ls-files --others` walks the tree three times). Verdicts were the same in every run (both guards passed); `testing/FR-2170/S1` compares them on seeded faults.

## What Changes

- **The lane guards run in one `mix gatehouse.step` (`testing/FR-2170`).** `mix gatehouse.step readonly,test_integrity` runs both steps in one VM, prints each step's report as before and exits 1 when either blocks. The hook and `precommit.sh` call it once and name each guard that blocked.
- **The lane guards start in the recorded gate environment (`testing/FR-2171`).** `in_gate_env/4` records the environment it re-runs in under the git common dir; the hook starts the guards with `MIX_ENV` set to it and `GATEHOUSE_GATE_ENV_GUESS` set. The run checks the guess against `cli/0` every time and re-runs as today when it is wrong, so the verdict always comes from the environment the run takes without the record.

## Non-Goals

- What either guard checks, or its verdict (`verification/FR-1002`, `verification/FR-1003`).
- The other static steps the owner measured (`openspec`, `gettext`, `source_rules`, `task_ledger`, kit inventory, the precommit driver). They run once per lane at its end (`testing/FR-2065`), not on every commit.
- The RESHER `gatehouse.step` alias (`compile`, then the task): most of the remaining 42.6 s is its `compile` check in `test`. It is RESHER's to change.
- The plugin's `precommit.sh` keeps starting in the default environment: it runs only for a session with no actor, not on loop lane commits.

## Impact

`packages/gatehouse` (`Gatehouse.StepRun`, `Gatehouse.Gates.in_gate_env/4`, `Gatehouse.Config` knob `GATEHOUSE_GATE_ENV_GUESS`, `priv/githooks/pre-commit`), `packages/gatehouse_openspec` (`priv/claude_plugin/scripts/precommit.sh`). A record file `<git common dir>/gatehouse/gate_env`.
