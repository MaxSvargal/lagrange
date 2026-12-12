## Context

`Warm.refresh/4` starts `ensure/4` in a task of the watch after the base moved; `from_commit/5` checks out the commit in one scratch checkout per repository (`_loop/warm/.scratch/<repo>`), keeps its `deps/` and `_build/` (`git clean -e deps/ -e _build/`), runs `Worktree.prepare/2` (`deps.get`, `compile` in `test`), then `mix deps.compile` for `dev` and in each package for `test` and `dev`, and `fill/4` copies the result into the key's seed.

## Evidence

- 178, 2026-12-11, read only: `.scratch/resher/_build/test/lib/ash/ebin` written 09:05, `deps/ash` dated 12-07; `_loop/warm/` holds `262fce58...lock.stale-*` at 22:35, 22:46 and 22:58 on 12-10.
- Elixir 1.20.4 `elixir@759443e:lib/mix/lib/mix/project_stack.ex:262-273`: a project's `config_files` are its own `compile.lock` manifest and, with `inherit_parent_config_files`, its parent's; `elixir@759443e:lib/mix/lib/mix/dep.ex:271` sets it for every dependency.
- Elixir 1.20.4 `elixir@759443e:lib/mix/lib/mix/tasks/deps.compile.ex:80-90`: with no names it compiles every available dependency; `elixir@759443e:lib/mix/lib/mix/tasks/deps.loadpaths.ex:106-160` compiles only those not ok, and path dependencies.

## Decisions

- D1: compile with `mix deps.loadpaths` when the starting seed's configuring files equal the new commit's. A dependency whose lock entry changed, or whose build is missing, is not ok and compiles; the rest are left alone. A changed config file that names a locked dependency can change what that dependency compiled, so it keeps the full `mix deps.compile`.
- D2: start from the seed, not from whatever the scratch holds. `_build/SEED` is removed at the start of a build and written after `COMPLETE`, so a builder that died leaves none, and the next build copies the newest whole seed back before it trusts the digest.
- D3: copy, do not hard-link, the seed's `deps/` into the scratch. The scratch fetches the new lock; git writes some files in place (`FETCH_HEAD`), which would change the old seed under a live slot.
- D4: the cost is one `prepared` event, `source` `seed_build`, as `coding-loop/FR-1633` D1 says. `Prepared.report/1` counts it apart from the slot figures.

## Risks / Trade-offs

- [Copying a seed into a lost scratch takes time] -> once per lost scratch, against a full compile of every dependency.
- [A seed written by this code carries `bytes` and `FAILED` lines in `COMPLETE`] -> the parser of older code reads every line after `source` as a manifest line and fails on them; every watch and runner of one host moves to the new code together on its restart.

## Forward review

### Related changes

- `measure-and-bound-the-package-dependency-seed` (`coding-loop/FR-1633`): its `prepared` event carries this build's cost, `source` `seed_build`.
- `coding-loop/FR-446`: the seed of one lock key, its one writer per key and its `COMPLETE` marker are kept.

### Options

Two-way door: compiling with `mix deps.compile` always and not seeding the scratch restores the full build.

### Load and time budget

A new key whose configuring files are unchanged compiles only the dependencies Mix finds stale, instead of every dependency in each package and environment. A lost scratch costs one copy of the newest seed.

### Complexity

One scratch lock per repository, one stamp file `_build/SEED`, one digest file of the configuring files per seed.

### Resource bounds

One scratch checkout per repository under `_loop/warm/.scratch`; seeds stay bounded by `warm_bytes` and the prune of `coding-loop/FR-446`.

### Recursion and re-entry

None: one build per repository at a time under its scratch lock; a second waits, then finds the seed whole.

### Failure and degraded mode

A builder that dies leaves no `_build/SEED`, so the next build copies the newest whole seed back first. A package that fails its compile is left out of the seed and named.

### Security and tenancy

No new path outside `_loop/warm`; written by the watch's account.

### Public interface

None new.

### Observability

The `prepared` event of each seed build names its key, the seed it started from, the packages built and the packages that failed.

### Second and third step

None planned.
