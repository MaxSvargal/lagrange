## Context

See proposal.md, Why.

## Evidence

- On a lane's branch the commit hook of an agent or runner runs `readonly` and `test_integrity` alone, and `lagrange-mix` already runs both in place.
- `gate_export` reads `.gatehouse.exs` and writes one file under the caller's `_build`.

## Decisions

- **D1. The staged files decide, not the task's words.** Markdown and OpenSpec YAML hold nothing to compile or format. Everything else, a contract test under `openspec/` among it, is code.
- **D2. The hook is not changed.** It chooses the steps; the shim only stops sending the command away first.
- **D3. With nothing staged the task runs in place too** and gives its own refusal at once.

## Risks / Trade-offs

- A tree without a build of the task still goes to a seat, as `deployment/FR-9364` sets.

## Forward review

### Related changes

- `run-a-light-gate-locally-when-the-check-host-is-busy` owns `in_place()` and its list; this adds two rows.

### Options

Two-way door: the change can be taken back by one commit. Letting every `task_commit` run in place would run the formatter of a project's plugins on a host that builds nothing.

### Load and time budget

One `git diff --cached` per `task_commit`, and one VM at nice 19 for seconds.

### Complexity

Two cases of one list.

### Resource bounds

No seat, no slot, no build.

### Recursion and re-entry

The hook's own `mix gatehouse.step` meets the same shim and runs in place.

### Failure and degraded mode

A task that cannot start in place says why in one line and goes to a seat.

### Security and tenancy

The commit runs the same hooks and guards as before; none is left out.

### Public interface

None new.

### Observability

A commit that still waits prints the seat's refusal.

### Second and third step

More file kinds without code can join the list when one is seen waiting.
