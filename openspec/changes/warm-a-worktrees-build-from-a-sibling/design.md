## Context

`LaneNew.clone_in/2` copies `deps` and `_build` with `cp -c` where the OS
has it. A copy keeps relative links, which resolve in the copy only when
the link's target is in the copy. When `deps/` is re-fetched, Hex sources
come back without the compiled output of a dependency's C step, which
lives in `deps/<dep>/priv` and `_build/<env>/lib/<dep>/priv` links there.

## Decisions

### D1. The check (`Gatehouse.OpenSpec.Warm.check/1`)

For each `_build/*/lib/<dep>` read each entry that is a symlink with
`File.lstat`/`File.read_link` and stat its target. A target that is
missing is a finding only when it points under a `deps/` directory (a path
dependency's link may dangle on purpose). For each dep under `deps/` whose
directory holds `c_src`, `Makefile` or `priv/native`, the dependency is
native: a finding when `deps/<dep>/priv` exists and holds no file at all, or
the `_build` side's `priv/` is a real directory holding no file. A native
dependency whose `priv/` was never built is left to the warm command's
compile step (SCR-001). A finding is `{dep, kind, fix}` where the fix is
`mix deps.compile <dep> --force` for a native dependency and the warm
command for a link. The check starts no `mix` and reads no file content.

### D2. The warm command

`warm(dir, opts)`:
1. Resolve the source: `--from`, else the main checkout of the repository.
   Refuse when the source has no `_build` or its `mix.lock` bytes differ
   from `dir`'s (the lock-equal path), falling back to D4.
2. Copy `deps/` and `_build/` with the copy of `clone_in/2`, replacing the
   target's; keep the target's git state and sources untouched.
3. Repair links by `testing/FR-1175`'s rule, so a link resolves in `dir`.
4. Run the check. For each native dependency it names, run
   `mix deps.compile <dep> --force` in `dir` and run the check again;
   what is still missing is an error naming the dependency.
5. Write the once-per-lock stamp of `testing/FR-1003`, so the session
   hook skips its preparation.

### D3. Refresh is the same call

An existing worktree is warmed again by the same steps; it is idempotent:
a second run with nothing changed copies nothing (the check passes and the
source and target have equal stamps).

### D4. A different lock

When the locks differ, `Ops.Lanes.prepare_deps/3` brings `deps/` to the
lock and `mix deps.compile` builds the rest. The command says so on stderr
and still runs the check at the end.

### D5. Where the check runs first

`Ops.Starter.check/2` runs `Warm.check/1` on the tree before it generates
the starter, and raises with the findings. `mix gatehouse.lane.new` uses
the warm command's copy step, so it gains the check.

## Risks

- A native dependency with no `c_src` and no `Makefile` (a Rust NIF):
  not detected; the check misses it and the starter still fails late.
  `rustler` precompiled artifacts sit in `priv/native`, so a `priv/native`
  directory with no file counts as native in D1.
