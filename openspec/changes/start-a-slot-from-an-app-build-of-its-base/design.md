## Context

A warm seed (`coding-loop/FR-446`) is `<warm>/<key>/`: `deps/`, the dependency apps of `_build/<env>/lib`, each
package's dependency apps with a `KEY` (`coding-loop/FR-1600`) and `COMPLETE` last, keyed by `Warm.key/3`
(`packages/lagrange_loop/lib/lagrange/loop/warm.ex:34`). The watch builds the base's seed after a base move in a
scratch checkout (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:464`, `from_commit/5`), and `Worktree.warm/3`
(`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:121`) seeds a slot whose key moved with `seed_slot/4`
(`packages/lagrange_loop/lib/lagrange/loop/warm.ex:298`), then runs the prepare steps `deps.get`, `compile`, `gatehouse.githooks` (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:14`). That
`compile` is where the own apps of the root and of every package build cold.

## Evidence

- Read in code: `fill/4` copies only apps named in `deps/` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:227`, `:250`); `build_packages/2` runs
  `mix deps.compile`, which compiles dependencies and not the package's own apps (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:489`).
- Read in Mix 1.20.4 (`mise.toml`, Elixir 1.20.4-otp-29; sources under the install's `lib/mix/lib/mix/`):
  - Mix compilers/elixir.ex line 104: a manifest whose stored working directory differs from `File.cwd!()` forces a full
    recompile of that project (`check_cwd` defaults to true; Mix tasks/compile.elixir.ex line 77 documents `--no-check-cwd`,
    since v1.19.2: "relocating the project root triggers a full build").
  - Mix compilers/elixir.ex line 442 to `:452`: a source is stale if its size changed, or a module it defines is stale, or its
    mtime differs from the manifest's and either a beam is missing (`missing_beam_file?/2`, `:385`) or its digest
    differs (`digest_changed?/2`, `:520`; blake2b of the bytes, `:527`). So new mtimes with equal bytes recompile
    nothing; the cost is one read and hash per source.
  - Mix compilers/elixir.ex line 41, `:74` to `:76`: `modified` is the manifest file's mtime; a parent (Erlang) manifest newer
    than it makes the old and new parent modules stale, and `:657` to `:679` treats a path dependency whose manifest is
    newer than ours as changed but marks only modules whose recorded timestamp is later than `modified`. A copy that
    gives the files the time of the copy can put one package's manifest after another's and invites that work.
  - Mix compilers/elixir.ex line 85 to `:88`: `mix.exs` newer than the stored project mtime stales the modules that call
    `Mix.Project`; `:93` and `:114` to `:140`: a `mix.lock` or `config/` newer than the stored config mtime reads the
    lock and config again and recompiles only the apps whose lock or config entry differs, unless the project's own app
    is among them. A new checkout makes both newer, and costs little when lock and config are the same bytes (the key
    guarantees that for the lock).
  - Mix tasks/compile.app.ex line 158 to `:168`: the `.app` file is written again when the lock, `mix.exs` or the beam
    directory is newer than it; cheap.
  - Mix compilers/elixir.ex line 918, `:979`: the manifest is `:erlang.term_to_binary({35, modules, sources, exports, parents,
    cache_key, cwd, deps_config, project_mtime, config_mtime, protocols}, [:compressed])`, sources stored relative to
    `cwd` (`:1275`, `:1313`, `:1390`), and the manifest's own mtime is set by `File.touch!(manifest, timestamp)`
    (`:984`).
- MEASURED 2026-11-28 on dev1 with Elixir 1.20.4: `File.cp_r!/2` of a file dated 2020-01-01 gives the copy the time of
  the copy (1795867804), not 1577826000. `Warm.copy_libs/2` uses `File.cp_r!` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:334`), so today's copy does not
  keep times.
- Read in code: `Worktree.warm/3` prepares a slot at a new key as `seed` and a slot at its old key as `slot`
  (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:121` to `:146`); the prepare event carries `source` (its callers, `coding-loop/FR-451`).

## What a copied build must preserve

| Item | Mix reads it as | Copy must |
|---|---|---|
| source bytes and sizes | `size != last_size` at Mix elixir.ex line 442 | be the base sha's bytes; the slot checkout is, at the ancestor sha or after the diff |
| source mtimes | only with a digest check (`:451`) | nothing: new mtimes cost a hash |
| manifest `cwd` | Mix elixir.ex line 104 | be the slot's package path, or the compile skips the check |
| manifest mtime | `modified` (`:41`, `:74`, `:657`) | be kept (`cp -p` form), in the order the seed had |
| beam files and `.app` | beam presence (`:385`) | be copied whole; the `.app` is rewritten if stale |
| `priv`, `include`, `src` links | link targets | be repointed at the slot (`relink/3`, `testing/FR-1175`) |
| Elixir, OTP, `cache_key` | `old_cache_key != new_cache_key` (`:104`) | match; the seed key holds the versions (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:34`) |
| absolute source path inside each beam | nothing at stale time | stay; stack traces and warnings name the scratch path until a file is recompiled |

A per-sha store therefore needs one path rewrite, the manifest's `cwd`, and none of the sources (relative).

## Decisions

### D1. The store lies beside the seed, per base sha

`<warm>/<key>/apps/<sha>/` holds, for the root and each package, the own apps of `_build/<env>/lib` (names not in
`deps/`), with `<package>/KEY` as in `coding-loop/FR-1600`, the path of the manifest `cwd` it was built at, and a
`COMPLETE` of sizes written last by rename. It is built by the watch right after the seed of the key is whole: the
scratch checkout is at `<sha>`, the watch runs `mix compile` in the root and in each package (nice 19, one at a time,
`+S 2`), and a package whose compile fails is left out, as in `build_packages/2`. One writer per sha under a lock file
as `ensure/4`. It is never linked: a slot copies it.

### D2. The working directory: rewrite it at the copy (recommended), or skip the check

The coder's `mix test` calls `compile` without our flag, so `--no-check-cwd` reaches it only through a `compile`
alias in each `mix.exs` or through every prepare and test command the loop builds (`@prepare`, `packages/lagrange_loop/lib/lagrange/loop/worktree.ex:14`,
runs `compile`; the coder's own `mix test` does not). Options:

- (a) Rewrite the manifest at the copy: read each `_build/<env>/lib/<app>/.mix/compile.elixir`, check the version
  element is 35 and `cwd` is the scratch path, replace `cwd` with the slot's path for that package, write it, and set
  its mtime back to the old one. The fallback. Cost: a dependence on Mix's private manifest tuple, guarded by the
  version check; any other shape leaves the app out of the copy and Mix builds it.
- (b) `--no-check-cwd` in `@prepare` only (recommended first try): the prepare compile then does nothing, the manifest is rewritten by that
  compile with the slot's `cwd`, and the coder's later runs see a matching `cwd`. Smaller, no private format, but the
  prepare compile runs before the coder and must succeed; with (a) it also stays a no-op. Choose (b) when task 1.1
  shows that the compile rewrites the manifest.
- (c) Build the store at the slot's own path: costs one build per slot, which is the problem.

Task 1.1 decides between (a) and (b) by a test over a real fixture project compiled with real Mix. The draft tries
(b) first and falls back to (a); both end with a rule "a copy whose compile builds a source is a miss".

### D3. Which sha

A slot's base is `origin/main` at reset. The store takes the newest sha that is an ancestor of the slot's base and
whole; Mix then compiles only the files `git diff <sha> <base>` touched and the modules that depend on them at
compile time. If the ancestor is more than `N` commits behind (default 200, a `Warm` option), the slot prepares cold:
a long diff costs what a cold build does and a stale store keeps its disk. A base off the main line (a branch) uses
the merge-base the same way.

### D4. Copy keeps times

The slot copy uses the form that keeps times (`cp -a --no-preserve=ownership`, or `File.cp_r!` followed by a
`File.touch!` to the stat the store recorded), and repoints links. The copy runs under the slot's lock, as
`seed_slot/4` does today.

### D5. Collection

The store keeps the 2 newest shas of a key and removes the rest after the next build; a key's store is dropped with
the key (`prune/3`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:388`). One sha is 150 to 250 MB (slot 8's own apps 124 MB, root and packages together
of the same order), so 2 shas on 5 keys stay under 2.5 GB. This does not touch the 3 keys and 7 days of
`coding-loop/FR-446`.

### D6. The figure

`Worktree.warm/3` adds `apps: hit | stale | miss` to the `prepared` event. Task 3.1 reads `mix lagrange.loop prepared`
(read only; the lane never runs it) by `source` and `apps` and states the median against the 300 s target; if the
median stays over 300 s with `apps: hit`, the remaining time is named by step (`deps.get`, `compile`, git hooks).

### Skipped

- Linking the own apps: a coder writes them, and a link would write into the store (the owner's "private copy").
- Per-sha stores for branches other than the base: a branch rarely starts a slot.
- Sharing with the 178 seats: `Gatehouse.BuildCopy` has its own rules.

## Risks

- The manifest tuple may change with an Elixir upgrade; D2(a) refuses another version, the compile then runs as today.
- The scratch checkout compiles with `MIX_ENV=test` only; a slot that compiles in `dev` finds nothing.
- Compile warnings: a copied package prints none for files it does not recompile, so a coder sees fewer than a cold
  build prints; the commit gate compiles with `--warnings-as-errors` on its own tree.
- Disk: the 94% used root of 130 (draft `0af406e6c`) has 18.9 GB free; D5 bounds the store at about 2.5 GB.

## Open questions

- D3: the distance of 200 commits, a person may set it. Main moves by a train every few minutes, so most slots start
  a few commits behind the newest store.
- D2: (a) or (b), decided by task 1.1's test, not by the owner.
