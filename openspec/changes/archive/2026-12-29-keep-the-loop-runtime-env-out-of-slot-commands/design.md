## Context

See proposal.md, Why. `Gatehouse.Worktrees.Add` already holds the list of Mix variables a worktree must not inherit; the runner spawned its slot commands without applying it.

## Evidence

- MEASURED 2026-12-19 on 178 at `6851f398c3`: `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex` ran `mix gatehouse.step readonly` in each slot with the unit's `MIX_BUILD_ROOT`; 33 min, 37 min CPU, load near 100 on 64 cores.

## Decisions

- **D1. One wrapper over `System.cmd/3`.** `Lagrange.Loop.Spawn.cmd/3` (first `SlotEnv.cmd/3`) adds the unset entries to the caller's `env`, skipping a variable the caller names, so a slot-own `MIX_DEPS_PATH` survives.
- **D2. A source scan holds the rule.** A test greps `lagrange_loop/lib` for a `System.cmd` with a `cd:` and fails unless it is `Spawn.cmd`; superseded by D3.

- **D3. One spawn helper for every child (`coding-loop/FR-10390`).** The scan covers `System.cmd`, `System.shell`, `Port.open`, `:os.cmd` and `:erlang.open_port` in all of `lagrange_loop/lib`, with an exempt file (`test/lagrange/loop/spawn_exempt.txt`) that is empty. The runtime's own builds name their variables (`Runtime`) or inherit them (`CodeFollow` compile, the hand run of `mix lagrange.loop`, through `inherit:`).
- **D4. The env is the parent's minus a scrub list, not a clean allowlist.** A clean env would drop `XDG_RUNTIME_DIR`, `SSH_AUTH_SOCK` and the loop database URL that `systemctl --user`, ssh and run units need; the variables that caused the incidents are unset unless named.
- **D5. The process group comes from a `bash` wrapper with job control** (`set -m`): dash has no job control without a tty and `setsid(1)` is not on macOS. The wrapper watches its stdin, so the group dies when the port closes, the caller exits or the BEAM dies; a timer signals it at the deadline (status 124); TERM to the wrapper reaches the group (`Spawn.stop/2`).
- **D6. Deadlines per kind**: probes 10 s, `systemctl`/`systemd-run`/agent sign-in 60 s, hooks and notifiers 5 min, git 10 min, mix steps and compiles 1 h, gates and remote gates 2 h, an agent turn 6 h, a lock holder (`Warm.take_lock/1`) and a hand run 24 h.
- **D7. The guards run as `agent`.** `TaskGate.guards/2` used to inherit the runner's `GATEHOUSE_ACTOR=runner`, under which a read-only edit is only reported. A `reported` guard result keeps no findings anywhere, so past runs cannot be replayed; the lane report gives the count from git instead.

## Forward review

### Related changes

- `start-every-child-mix-of-the-gates-from-one-environment` (`gates/FR-078`): the same idea for the gate packages' child `mix`; this change is the loop runner's side and reuses `Gatehouse.Worktrees.Add`'s list.

### Options

Two-way door: the helper and the scan can be removed; slot commands then inherit the service env as before.

### Load and time budget

One list append per spawned command; the scan reads `lagrange_loop/lib` once per test run.

### Complexity

One module of two functions, one public accessor in gatehouse.

### Resource bounds

None: no data is read or kept.

### Recursion and re-entry

None.

### Failure and degraded mode

A variable that is not set stays unset; a command that needs the runtime build names it in `env`.

### Security and tenancy

No credential is read or passed; only build variables are unset.

### Public interface

New `Lagrange.Loop.Spawn.env/2`, `cmd/3`, `open/3`, `stop/2` and `scrubbed/0` (internal tier); new `Gatehouse.Worktrees.Add.unset/0`.

### Observability

None needed: a slot that builds in the runtime build shows as one shared `_build` and the load of the step.

### Second and third step

Move the gate packages' child `mix` sites onto one module (`start-every-child-mix-of-the-gates-from-one-environment`).
