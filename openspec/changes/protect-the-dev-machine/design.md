## Context

See proposal.md, Why. The facts the design rests on, read on `main` at ca0233f7:

- `Gatehouse.HeavyRun` (`testing/FR-935`) is already the machine-wide queue: a loopback port at 47047, held by `hold/2` for a whole run and `turn/2` for one scenario or image build. `mix prepush` (`Gatehouse.Gates.main/3`), `mix test.lanes` and `mix gatehouse.heavy` go through it. It checks nothing about the machine.
- `ops/test/platform/backups_container_test.exs:65` refuses in `setup_all` because the Docker VM had 807 MB free and the test needs 1.17 GB; the run had spent about 25 minutes before that test.
- `Gatehouse.Sobelow.run/2` runs `mix sobelow --skip --exit medium --threshold medium --root <dir>` per project. sobelow 0.15.0's `Finding.fingerprint/1` hashes `[type, vuln_source, filename, vuln_line_no]`, so a `.sobelow-skips` row is tied to a line number.
- 13 rows across `packages/*/.sobelow-skips`: eight `Misc.BinToTerm`, two `XSS.SendResp`, one `XSS.ContentType`, one `Config.CSP` and one `Config.Secrets` on `config/config.exs`. Two are not inside a function.

## Goals / Non-Goals

**Goals:** a heavy run that will run out of disk fails in seconds, saying so; a reviewed skip survives unrelated edits and ends when its line changes.

**Non-Goals:** a memory floor; pruning from a gate; new Sobelow checks.

## Decisions

### D1. The probe runs after the lock, before the first step

`HeavyRun.hold/2` calls a probe once it holds the port and before `fun`, so the number read is the one the run will have. The probe is `Gatehouse.HeavyRun.DockerDisk.free_bytes/0`: `docker run --rm --entrypoint df <image> -B1 /` with an image the run already pulls (the pinned `elixir` image), parsed for available bytes. It returns `{:ok, bytes}` or `:no_docker`. It is injectable through application env for tests, which is how S1–S4 run without filling a disk. Alternative: probe before taking the lock. Rejected: a run that waited 20 minutes behind another would act on a stale number.

### D2. The floor in config

`.gatehouse.exs` `heavy_run: [docker_free_floor: 3_000_000_000]`; `0` turns the check off. A run uses Docker when its gate's step list has a step with `docker: true` or the label is a `turn/2` scenario or image build. The refusal message names free bytes, the floor and `docker system df`; it does not run a prune.

### D3. A skip table keyed by code, with a reason

`.sobelow-skips.tsv` per project, columns `check`, `file`, `line_text`, `reason`. `Gatehouse.Sobelow` runs sobelow with `--format json` and without `--skip`, reads each finding's type, file and line, reads that line's trimmed text from the file, and drops a finding a row matches on all three. The JSON run keeps the exit decision in Gatehouse, so the step passes only when no unmatched finding remains at medium or above.

Alternative: sobelow's `# sobelow_skip ["Check"]` comment above the function. Rejected: it cannot skip `Config.Secrets` in `config/config.exs` or `Config.CSP` on a router pipeline, which are not functions, and it carries no reason. Alternative: keep sobelow's fingerprint file and re-mark after edits. Rejected: that is the failure this change removes.

### D4. A migration task, then the old file fails

`mix gatehouse.sobelow.migrate` reads each `.sobelow-skips`, takes the file and line number from each row, writes the line's text into the table with `reason` taken from the project's `SOBELOW-SKIPS.md` row when one exists and empty otherwise, and deletes the old file. Empty reasons then fail the step until a person writes them, which is the review the old file never asked for.

### D5. The rehearsal holds the lock the way Molecule does

`mix host.rehearse` wraps its fixture path in `Gatehouse.HeavyRun.turn/2` behind the same `Code.ensure_loaded?/1` guard `LagrangeHost.Molecule.in_turn/2` uses (`molecule.ex:237`), so `lagrange_host` keeps no compile-time dependency on Gatehouse. Alone, `turn/2` takes the machine's port; `hold/2` stays internal to Gatehouse (b80f4a2a). The scenario path already takes a turn inside `Molecule.run/4` and is unchanged. The lock stays the loopback port of `testing/FR-935`. A `flock` under the user's cache directory was considered and rejected, because the port already frees itself when its holder dies and a second lock would split the queue in two.

### D6. A worktree owns its deps

The root cause is a shared mutable directory, not a missed check. `lagrange-wt/main/deps` links to `lagrange/deps`, so a `mix deps.get` in any worktree rewrites the dependencies of all of them. The fix gives each worktree its own copy, and the check refuses the shared shape. `deps_own` runs first in precommit and reads two facts: `deps`'s resolved path against the checkout root, and each dependency's Mix status against the lock. It needs no compile, so it fails in a second. `mix gatehouse.worktree add PATH BRANCH` runs `git worktree add`, clones `deps` and `_build/dev` and `_build/test` from the main checkout with `cp -Rc`, which is copy-on-write on APFS and costs no disk until a file changes, then runs `mix deps.get` in the worktree. Rerunning it on an existing worktree only runs the last step. Alternative: a precommit check alone. Rejected, because Mix's own `deps.loadpaths` already refuses a mismatched dependency on compile, and the cost the finding records is the cold compile after an agent copied `deps` by hand. Alternative: keep the link and run `mix deps.get` before each gate. Rejected, because it rewrites the other worktrees' dependencies under their running suites.

`prepare-the-checkout-a-session-opens`, on `lane/resher-proposals` and not on this base, runs `mix deps.get` when a session opens in a worktree without its lock's stamp (`testing/FR-1003`). Run in a worktree whose `deps` is a link, it would rewrite the shared directory. When both land, that hook calls `mix gatehouse.worktree` for a linked `deps`.

### Enforcement

FR-945 by `HeavyRun.hold/2` itself, so every heavy entry point gets it; FR-946 by `Gatehouse.Sobelow` in precommit; FR-1024 by the `deps_own` step in precommit.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.HeavyRun` | Extended with the probe; no second queue. |
| `docker system df` | Named in the refusal; not run. |
| sobelow `--format json` | Reused for findings; Gatehouse owns the skip match. |
| sobelow `# sobelow_skip` comment | Rejected (D3). |
| `.sobelow-skips` + `Finding.fingerprint/1` | Retired by D4. |
| Axonn `SOBELOW-SKIPS.md` | Its reasons feed the migration's `reason` column. |
| `docs/agents/testing-runs.md:80-85` `cp -Rc` note | Adopted as the worktree command's clone step. |
| Mix `deps.loadpaths` lock check | Kept; `deps_own` adds the link check and the fix line. |

## Risks / Trade-offs

- [The probe costs a container start per heavy run] → About a second, against a run of minutes; `docker_free_floor: 0` drops it.
- [`df` inside a container reads the wrong filesystem on some Docker setups] → The probe reads `/` in a container whose root is on the VM's data disk on Docker Desktop and on Linux's overlay root; a test pins the parse, and the assumption is stated in the proposal.
- [Two identical flagged lines share a row] → Accepted; both are the same reviewed code.
- [A clone outside APFS copies every byte] → The command prints the size first. Linux hosts run no worktrees today.

## Migration Plan

Lands in Lagrange with its 13 rows migrated and reasons written in the same change. Axonn runs `mix gatehouse.sobelow.migrate` after its pin bump. Rollback is a revert.
