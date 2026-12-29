## Context

See proposal.md, Why. Lane L5 of the review's rehearsal plan: the product generator and the scripted CLI the later lanes (L6 `rehearse.prod`, L7 faults) build on.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/stand/replay_cli.ex`: turn N is `$(cat "$replay/count") + 1`, one counter for every caller.
- `packages/lagrange_loop/lib/lagrange/loop/stand/world.ex`: `coder/2` returns `WorldCoder` or `Stand.Live`, never `Lagrange.Loop.Agent.Cli`.
- `~/manual/review-1219/test-architecture.md`, sections 6.3 and 6.8 (lane L5).

## Decisions

- **D1. The generator is a module, not yet a Mix command.** `ScratchProduct.changes/2` returns the change map `Stand.Fixture.repo!/3` already writes, so the World and a later `mix lagrange.loop rehearse.product` share one source.
- **D2. `rh-claude` is a POSIX shell script.** The real `Agent.Cli` execs it like `claude`; an escript or BEAM per turn would cost seconds per turn and hide nothing the shell does not show. Its script is line-based (`TASK TURN ACTION ARGS...`), which `awk` reads, instead of the `rehearsal/script.exs` the review sketched.
- **D3. A turn is keyed by change, task list and role.** The prompt's `Change:` and `Tasks:` fields (`Lagrange.Loop.RolePrompt`) name them on every coder prompt; a reviewer prompt has no `Change:`, so its key falls back to the worktree's name.
- **D4. A reviewer turn reports one `Read` per `lib/` module.** `coding-loop/FR-10143` turns a pass with fewer reads than library files into `unknown`; reading every module is always enough.
- **D5. The loop's test repo holds a sandbox connection up to 15 minutes.** DBConnection's default ownership timeout of 120 s ended the two-world test midway; a whole-loop World test is legitimately longer.

## Risks / Trade-offs

- [The task text of a batched session] -> each task of the `Tasks:` list plays its own action for the session's turn number.
- [A probe holds the turn's whole environment] -> it is written under the install directory, outside the worktree, never committed; a real sign-in token would be in it, which the rehearsal never has.

## Forward review

### Related changes

- `prove-no-run-stalls-on-the-simulation-stand` (`coding-loop/FR-2188`): the World and `Stand.Fixture` this change extends.
- `simulate-the-loop-with-a-fake-agent`: `Stand.ReplayCli`, the replay CLI this one replaces for parallel slots.

### Options

Two-way door: test-support modules and one World option; removing them changes no runtime path.

### Load and time budget

One shell process per turn (sed, awk, cp); the 8-change World test takes about 2 minutes per world on a seat.

### Complexity

Two small modules, one World clause, one config line.

### Resource bounds

Probe and state files grow by one per turn under the install directory, which a test's tmp dir removes.

### Recursion and re-entry

None. A resumed turn counts on from its key's file.

### Failure and degraded mode

The CLI's stderr goes to `stderr.log` in its install directory; a missing script line plays `edit`.

### Security and tenancy

No credentials are read or written; the CLI calls no network.

### Public interface

`Lagrange.Loop.Stand.ScratchProduct.changes/2`, `Lagrange.Loop.Stand.RhCli.install!/1` and `probes/1`, World option `cli:`; all `tier: :internal`.

### Observability

One probe file per turn names run, key and turn.

### Second and third step

L6: `mix lagrange.loop rehearse.product` writing a Mix project with real gate steps around these files; L7: spin, limit and usage actions with the faults.
