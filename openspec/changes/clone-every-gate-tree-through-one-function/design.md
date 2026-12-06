## Context

Nine sites copy `deps` or `_build` for a gate tree, each with its own flag order and fallback. 92362cdaa6 fixed the
lost mtimes by editing all nine.

## Decisions

- **D1. The script is the one implementation.** `ops/scripts/prepare_deps.exs` runs before the packages compile and the
  plugin's shell scripts run without a VM, so the copy lives in a shell script under `packages/gatehouse/priv/bin`, and
  `Gatehouse.Tree.clone/2` runs it from `Application.app_dir(:gatehouse, "priv/bin")`. No second implementation in
  Elixir.
- **D2. The OS picks the flag, not a try order.** On Linux `-c` is GNU's `--preserve=context`, so a list that tries
  `-c` first never reaches `--reflink=auto` there. The script asks `uname -s` once.
- **D3. Whole or nothing, as `prepare_deps.exs` does it today.** A partial directory beside TO, then `mv`; a failed
  copy removes it.
- **D4. The stamp is a fact, not a policy.** `.gatehouse-clone` records the source, the time and the SHA-256 of the
  source checkout's `mix.lock`; `count-dependency-recompiles-in-every-gate` decides what a recompile on it means.
- **D5. `lane_new.ex`'s `-H`.** It follows a symlinked `deps` at the top only; the script takes `-H` as an option and
  passes it through.

## Evidence

- `git show 92362cdaa6`: the nine sites and their flag lists; `task_gate_snapshot_mtime_test.exs`, its `cp` shim that
  refuses `-c` and `--reflink`, is the model for `testing/FR-2057/S2`.
- `mix usage_rules.docs File.cp_r`: "For regular files, their respective file modes are preserved"; no word of times.

## Forward review

### Related changes

- `count-dependency-recompiles-in-every-gate` (draft): reads the stamp; depends on this change.
- `seed-a-new-worktree-from-the-main-checkout`, `share-one-read-only-dependency-build-across-slots` (approved): what is
  copied; this is how.

### Options

Two-way door: the call sites keep their arguments; the script can be replaced in one place.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Shell script plus a thin Elixir caller | 1 script, 1 module, 9 call edits | same | a missing script path | ~120 |
| Elixir module only | 1 module | same | the scripts and `prepare_deps.exs` keep their own | ~100 + 3 copies |
| Leave the nine | none | ten, eleven | the next flag fix misses one | 0 |
| Choice: shell script plus caller | | | | |

Switch if: a non-POSIX host joins; then the module grows a native branch behind the same function.

### Load and time budget

The same `cp` as today; one extra `uname` and one `mv` per copy.

### Complexity

O(files copied), as today.

### Resource bounds

One partial directory per copy at a time, removed on failure.

### Recursion and re-entry

n/a: the script calls only `cp`, `mv`, `rm` and `uname`.

### Failure and degraded mode

A failed copy leaves TO absent, so the caller's existing cold-build path runs, as on a fresh checkout.

### Security and tenancy

Paths come from the caller; the script quotes them and runs no shell expansion of their contents. No tenant data.

### Public interface

New: `Gatehouse.Tree.clone/2` and `priv/bin/gatehouse-clone-tree`. The nine sites keep their public functions.

### Observability

The script prints the flag set it used on stderr; the stamp records each `_build` clone.

### Second and third step

Count copies per gate in the step table if copy time shows in the pre-step row of
`count-dependency-recompiles-in-every-gate`.

## Open questions

- `packages/lagrange_gen` names `gatehouse` as optional (`packages/lagrange_gen/mix.exs:83`). Options: (a) `mix
  lagrange.upgrade` calls `Gatehouse.Tree.clone/2` and `gatehouse` becomes a required `only: [:dev, :test]` dependency
  of `lagrange_gen`; (b) it calls the script by the path the plugin uses and keeps the dependency optional; (c) the rule
  exempts `lagrange.upgrade.ex` with a reason. Recommended: (b), no dependency change and no exemption.
