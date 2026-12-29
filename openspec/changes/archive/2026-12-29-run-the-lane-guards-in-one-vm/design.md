## Evidence

MEASURED 2026-12-11 on 178, on a copy of the RESHER loop checkout (medians of three interleaved runs, user+sys of every process the run starts): the whole `pre-commit` hook of an agent's lane commit took 91.6 CPU s, 93.7 wall s and 6 BEAMs before; 42.6 CPU s, 39.8 wall s and 3 BEAMs after, with `gate_env` recorded; 54.5 CPU s and 4 BEAMs on a clone's first commit. The full table and the `strace` counts are in `proposal.md`, `## Evidence`.

## Forward review

### Related changes

- `gate-a-lane-once-at-hand-back` (`testing/FR-2064`, `testing/FR-2065`): names the two guards a lane commit runs; this change runs the same two in one VM.
- `bound-a-commit-hooks-build-lock-wait` (`testing/FR-2141`, `testing/FR-2142`): the hook's `run_step` that ends a step with its commit and bounds a lock wait; the one guard run goes through it unchanged.
- `2026-12-06-assert-the-gate-environment-after-a-converge` (archived): the gate environment `in_gate_env/4` re-runs in; this change records it and starts there.

### Options

Two-way door: the hook's call and the record file are local to a checkout; going back to two `mix gatehouse.step` calls is a one-line hook edit, and a missing or wrong `gate_env` record falls back to today's re-run.

### Load and time budget

One lane commit's guards: 42.6 CPU s and 3 BEAMs, from 91.6 CPU s and 6 BEAMs (`## Evidence`). The guards themselves are a few `git` reads; the rest is RESHER's `compile` check in `test`.

### Complexity

O(files in the tree) per guard run, as before; the run walks the tree once per guard instead of once per VM.

### Resource bounds

One `mix gatehouse.step` VM, in its own process group under the hook's `run_step` (`testing/FR-2141`), ended with its commit or after `GATEHOUSE_LOCK_WAIT_S` on a held build lock. The record is one short file under the git common dir; a crash leaves at most a stale record, which the next run checks against `cli/0`.

### Recursion and re-entry

A commit made inside a gate run carries `GATEHOUSE_IN_HOOK` and runs no guard; `GATEHOUSE_GATE_ENV_GUESS` is dropped from what the run starts, so a nested run does not inherit the guess.

### Failure and degraded mode

A wrong or unreadable `gate_env` record re-runs in the environment `cli/0` declares, as today, and the verdict is the same. A blocked guard refuses the commit and names which guard blocked.

### Security and tenancy

n/a: the guards read the local checkout and write one file under its git dir; no secret, tenant or network boundary is crossed.

### Public interface

`mix gatehouse.step NAME,NAME...` accepts a comma-separated list and runs each step in one VM; a single name runs as before. The knob `GATEHOUSE_GATE_ENV_GUESS` and the record `<git common dir>/gatehouse/gate_env` are new.

### Observability

The hook's output names each blocked guard; the CPU and BEAM counts of `## Evidence` are re-measured on a seat clone (task 3.1).

### Second and third step

The other static steps run once per lane at its end (`testing/FR-2065`); the remaining cost is the product's `compile` check, which is its own to change.

## Shared prerequisites within one invocation

A comma-separated run retains the result of each prerequisite, including
an earlier requested step, only until the command exits. A failed dependency
blocks every step that needs it. Independent steps still run and the report
keeps request order. A new invocation starts empty. The batch accepts no
step-specific arguments or file selection, so names identify the same inputs.
