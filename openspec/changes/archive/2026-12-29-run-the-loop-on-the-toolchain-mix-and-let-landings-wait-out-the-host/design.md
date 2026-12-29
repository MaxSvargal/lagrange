## Context

See proposal.md, Why. On base `e965e5185`: `Lagrange.Loop.ServiceUnit.write/2` (`packages/lagrange_loop/lib/lagrange/loop/service_unit.ex`) took the first executable `mix` on the `PATH` of `setup`; the loop_host role links `lagrange-mix` as `~/.local/bin/mix` first on that `PATH` (`deployment/FR-1676`). In `lagrange-lane-gate`, `queue_wait` is set only for a heavy claim with `--wait`; a light claim refused by `host_busy` exits 75, and only a refusal for seats (`seat_short`) enters the landing wait.

## Decisions

- D1. The unit's mix is the running Elixir's: `bin/mix` beside `lib/elixir` of `:code.lib_dir(:elixir)`. `setup` runs on the toolchain's mix (the shim runs `mix lagrange.loop` here, `deployment/FR-1676`), so this is the pinned install, the one the orchestrator's drop-in names. One source, no wrapper detection: the PATH lookup is removed, not given a skip list.
- D2. The bin directory is appended to the unit's `PATH`, not prepended: the loop's own child `mix` commands must still reach `lagrange-mix` first (`deployment/FR-1676`), while the real `mix`'s `#!/usr/bin/env elixir` finds an `elixir`.
- D3. The drop-in goes only when the unit's own `ExecStart` mix has an executable `elixir` beside it, the same test the unit's writer passes; a unit still on the wrapper keeps the orchestrator's drop-in.
- D4. A landing waits out the host in the existing landing wait, so lane claims yield to it through `land_waits` as they do for seats (`coding-loop/FR-1970`); only `--wait` opts in, and only a refusal ending `the host is busy` qualifies. The bound is `LANE_GATE_LOAD_WAIT_S`, the heavy wait's, counted while the refusal is for the host; a refusal for seats keeps today's unbounded wait.

## Risks

- A pin bump leaves the unit on the old install's absolute path until `setup` reruns; the bump moves the checkout's commit, so the converge reruns `setup`.
- While a landing waits out the pressure, lane claims are refused for up to `LANE_GATE_LOAD_WAIT_S`; they would be refused for the pressure anyway.

## Forward review

### Related changes

- `admit-a-gate-run-by-cpu-pressure-and-free-memory` (`deployment/FR-1586`), `let-an-attached-heavy-gate-wait-in-the-heavy-queue` (`deployment/FR-560`), `make-the-land-queue-the-one-landing-path` (`coding-loop/FR-1970`), `run-the-loop-the-same-on-every-host` (`coding-loop/FR-141`), `build-and-test-only-on-the-check-host` (`deployment/FR-1676`): refined, none superseded.

### Options

Two-way door: the unit's mix source and the landing's wait condition are each one function or one branch.

### Load and time budget

`setup`: two file stats. A waiting landing polls `refusal` every `LANE_GATE_POLL_S`, as a seat wait does.

### Complexity

O(1) per poll beyond today's `refusal`.

### Resource bounds

One wait file per waiting landing in `lane-gate-REPO-land-wait`, removed on exit; the wait is bounded by `LANE_GATE_LOAD_WAIT_S`.

### Recursion and re-entry

n/a.

### Failure and degraded mode

No toolchain mix: `setup` fails naming the directory and writes no unit; the old unit and any drop-in stay. A landing past the bound exits 75 as before.

### Security and tenancy

No new input; the drop-in task removes one fixed file name of the account's own unit.

### Public interface

The lines `place P, this landing check waits for the host` and `waited S s for the host; REFUSAL`; `ServiceUnit.write/3`. Compatible.

### Observability

The landing's lines name its place and the refusal it waits on; the converge reports the drop-in task changed.

### Second and third step

A detached landing could join the detach queue for host refusals the same way.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/service_unit.ex:1-60`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1985-2005`.
