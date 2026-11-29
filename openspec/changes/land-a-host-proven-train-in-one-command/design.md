## Context

See proposal.md, Why. The host side exists: `lagrange-prepush --wait
SHORT` blocks on a run and prints `refreshed S to R` when the run merged
`main`, then `prepush S passed; log STEM.log` or `prepush S failed with N`;
`--attach BRANCH` waits on the newest run of a branch; the derive phase
leaves `STEM.records.patch`; a green refreshed run pushes R to its branch
on the mirror. The Mac side exists in pieces: `Gatehouse.Handback.Host`
waits and fetches the patch, `Gatehouse.PassImport.import_pass/5` imports
a pass with a patch, `Ops.Land.Batch` builds throwaway worktrees and leased
pushes. The pre-push hook (`packages/gatehouse/priv/githooks/pre-push`)
refuses a push whose commit has no `prepush` row in the pushing checkout's
`_build/prepush.passed`.

## Goals / Non-Goals

**Goals:** one command from a prepush id or a train branch to the declared
refs, safe to rerun; a queue that never waits past a clock for size.

**Non-Goals:** a new host script, a new queue, or a new push path.

## Decisions

### D1. The host run is the only proof

The command waits with the host's own `--wait`/`--attach` and refuses on
any non-zero exit. The commit it lands is R from `refreshed S to R` or the
run's own commit. Both are short in the output, so the command fetches the
handback remote and resolves them with `git rev-parse --verify
SHORT^{commit}`. Alternative: read the verdict row from the host's
verdict file. Rejected: the wait already carries the exit and the log
stem, and Handback.Host parses the same lines.

### D2. Import in a throwaway worktree, record in the caller's ledger

`PassImport.import_pass/5` with a patch commits the records on the
checkout's HEAD, so it needs a checkout at R. The command adds a detached
worktree at R (`Ops.Land.Batch`'s `tree/2` shape), imports there, then
imports that worktree's row into the caller's root with a plain import
whose reader is the worktree's ledger (`Ops.Land.Batch.record_pass/2`
shape). The pre-push hook then finds the row in the caller's ledger. The
caller's branch and index never change. Alternative: run the push from the
worktree. Rejected: the hook keys on the pushing top level, and a
worktree removed after the push loses its ledger for a rerun.

### D3. Declared refs only, leased, through the hook

`land: [publish: [{"server", ["main", "green"]}, {"origin", ["main"]}]]`
in `.gatehouse.exs` is the whole push surface. Each remote gets one
`git push --atomic --force-with-lease=refs/heads/REF:OLD REMOTE C:refs/heads/REF...`,
OLD read with `git ls-remote` just before. No `--no-verify`. The remotes
are pushed in the declared order, so the mirror moves before the origin.
The origin's second push URL is the mirror itself; git reports that URL
up to date before it checks the lease, so the second push does not fail
there.

### D4. Idempotence by ancestry

Before anything, if the handback remote's `main` M contains R, the landing
is done on the mirror. The command imports nothing; for each declared ref
that does not contain R it pushes M leased on its value, and the hook
still demands M's row. If no ref lags, it prints `already landed`. If M
does not contain R and is not an ancestor of R, main moved: refuse.

### D5. Cadence is a reading of the queue

`Gatehouse.OpenSpec.Land.overdue(root, hours, now)` reads the queue file
and the lander and owner locks it already keeps, and returns the oldest
entry, its wait and its holder, or nil. `status` prints it; the watch,
once it runs the lander (`land-green-lanes-in-host-trains`), starts the
lander when the queue is overdue and nothing holds it. No timer process.

## Edge cases

- A wait lost to ssh (exit 255) is a refusal with the command to rerun;
  nothing was imported.
- A run with no records patch imports R's own tree.
- `--train BRANCH` with no run of the branch: the host's `--attach` exits
  non-zero, and the command refuses.

## Reuse record

- `Gatehouse.Handback.Host`: the records path from the wait output, the
  patch fetch and the ssh reader; made public, not copied.
- `Gatehouse.PassImport.import_pass/5`: both imports, unchanged.
- `Ops.Land.Batch`: worktree creation and removal, `push_args` leases,
  `Landed.record/3` after a push; called, not copied.
- `Gatehouse.OpenSpec.Land`: the queue, lander lock and owners; `overdue/3`
  reads them.
- `mix gatehouse.passed.import`: the hand command this replaces; same
  module underneath.
- `Ops.Land.run/3` (`coding-loop/FR-256`): merges and proves locally; not
  adopted, the host already proved the train.

## Risks / Trade-offs

- [The origin's mirror push URL rejects a lease] → pushes in declared
  order; the mirror is up to date by then (D3). S1 covers a two-URL origin
  only on the host run of task 3.1.
- [A short sha matches two commits] → `rev-parse --verify` fails and the
  command refuses.

## Forward review

### Related changes

`mix gatehouse.openspec.related` ranks `land-green-lanes-in-host-trains`
(the watch's lander and the train intake; FR-650's watch part waits on
it), `import-a-pass-from-its-seat-and-find-the-agent-cli` (the seat path;
this reads `handback:` until it lands) and `land-a-batch-in-one-command`
(the Mac-proved path beside this host-proved one). `keep-coding-while-the-train-proves`
and `run-the-product-canary-after-the-landing` are unaffected.

### Options

Two-way door: a mix task flag and a config key; removing them leaves the
hand steps, which still work.

### Load and time budget

One ssh wait (the host run's own time), one fetch, one worktree add (about
2 s on the Mac without a build), one import, two pushes. No compile, no
test run on the Mac.

### Complexity

Constant per landing; the queue reading is linear in queue entries (under
20 today).

### Resource bounds

One worktree, removed in an `after` block; one temp patch file, removed
after the import. No process outlives the command.

### Recursion and re-entry

The pushes run the pre-push hook, which only reads the ledger. A second
run while the first runs: the second's leases fail on refs the first moved,
and its rerun is the idempotent path.

### Failure and degraded mode

Red run, moved main, lost host, failed import: each exits non-zero naming
the step, before any push. A failed push leaves the earlier remote moved;
the rerun pushes the lagging remote only (D4).

### Security and tenancy

No secret is read or written; ssh uses the operator's agent with
`BatchMode=yes`. The push surface is the declared list, and the hook still
guards each push.

### Public interface

New: `mix lagrange.land --prepush SHORT | --train BRANCH [--push]`,
`land: [publish:, cadence_hours:]`, `Gatehouse.OpenSpec.Land.overdue/3`, an
`overdue:` line in `mix gatehouse.land status`. Existing flags unchanged.

### Observability

`Landed.record/3` rows per landing; the decision log counts hand steps;
`status` shows `overdue:`.

### Second and third step

The loop's lander can call the same module after a green train, so no
person step is left. At 10x trains the cadence keeps queue age bounded.
