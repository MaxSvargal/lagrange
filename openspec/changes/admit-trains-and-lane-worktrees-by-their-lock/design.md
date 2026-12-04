## Context

`Lagrange.Loop.Ready.check/2` (`coding-loop/FR-691`) checks the disk, runs `mix deps.loadpaths --no-compile`, fetches once on a mismatch and reads the build's links. It runs only in `Gate.check/4`. A lane or train worktree is made by `LaneNew.create/3` or by hand, and a landing merges branches into it later.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61 as dev2, on `origin/main` 526adf831:

- The incident, from its output file: `~/orch/train11-1124-check.log` (210 bytes, written 08:44:48) reads `Unchecked dependencies for environment test:`, `* ash (Hex package)`, `lock mismatch: the dependency is out of date. To fetch locked version run "mix deps.get"`, `** (Mix) Can't continue due to errors on dependencies`. The train had copied `deps/` from the warm checkout before the merge; the merged branch raised ash from 3.37.2 to 3.38.0 (`~/orch/ashcve-lg-1124.md`, lines 7-24). I did not re-run the train.
- `Ready.check/2` has one caller: `git grep -n "Ready\.check" -- packages` finds `packages/lagrange_loop/lib/lagrange/loop/gate.ex:172` and `:164` only.
- `LaneNew` decides warm or clone once, by comparing the two `mix.lock` files at creation (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:238-239`), and fetches nothing. `Steps.merge/4` merges the branch into the lander's worktree and runs no readiness check (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:194-200`).
- The loop's own gate logs hold the same failure from slots: loopbugs-1124 (`~/orch/loopbugs-1124.md`, section B) counts 3 of 217 gate logs in 24 h that ended on a deps lock mismatch in the slot, for example the log `65a9ed42-precommit-c8134a4.log`, line 4.
- There is no train code in `packages/*/lib` (`git grep -n -i train -- 'packages/*/lib'` finds nothing): trains are built by hand today, so the train caller is stated for `coding-loop/FR-649` (approved, unbuilt) and the hand path is covered by `mix gatehouse.worktree.ready`.
- `git grep -n -i "lock mismatch\|deps.get"` over the changes of the 116 unmerged branches that carry changes (listed by `git diff --name-only origin/main...BRANCH -- openspec/changes`) finds only copies of `fetch-dependencies-when-the-lock-moves` and `keep-the-loop-checkout-ready-before-a-command-runs`, both about the loop's checkout.

## Goals / Non-Goals

**Goals:** a worktree whose lock moved is made ready before the command that would die; one implementation.

**Non-Goals:** the seat, the queue, the disk floor.

## Decisions

### D1. One module in gatehouse_openspec

`Gatehouse.OpenSpec.Ready.check(dir, opts)` holds the lock part (`deps.loadpaths --no-compile`, one `deps.get` on a mismatch, a second `deps.loadpaths`) and the build part (`Warm.check/1`), returning `:ok` or `{:refused, :not_ready, line}`. `Lagrange.Loop.Ready.check/2` keeps `disk/2` and calls it, so `coding-loop/FR-691/S1` and `S2` hold unchanged. `:cmd` stays the test seam.

Alternative rejected: call `Lagrange.Loop.Ready` from `gatehouse_openspec`. The dependency runs the other way.

### D2. When it runs

- `LaneNew.create/3`: after `prepare/2`, unless `no_ready: true` (`--no-ready`).
- The lander: after `Steps.merge/4` and `Steps.rebase/2` when `git diff --name-only OLD NEW -- mix.lock` is not empty for the range just applied. A merge that leaves `mix.lock` alone runs nothing.
- The train command of `coding-loop/FR-649`: the same condition after each merge.
- `Lagrange.Loop.Worktree.create/5`: after `placed/3`, unless `ready: false`.

A refusal is the cause named, never a queue ticket and never a guess: only a failed `mix deps.get` refuses. A mismatch that one fetch repairs is repaired and the command goes on (the user rule: never fail what the platform can repair).

### D3. The command

`mix gatehouse.worktree.ready [DIR]` prints `ready` or the finding and exits 0 or 1. It changes no tracked file; it may change `deps/` and `_build/`, as FR-691 does.

## Risks / Trade-offs

- A `mix deps.get` needs the network or a warm registry cache; offline, the fetch fails and the refusal names it, where today the command dies later with a longer message.
- A lander merge of a lock bump now costs the fetch inside the landing lock. It is the same fetch the next command would run, and the lock is held for it.
