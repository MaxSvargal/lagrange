## Context

See proposal.md, Why. Read at `62429c6f`:

- `IdNext.next/4` takes the maximum of ids declared in tracked spec headings and ids cited in source, plus one (`id_next.ex:31-43`). `declared/3` runs `git grep -h -E '^###[[:space:]]+Requirement:' -- 'openspec/*spec.md'` in the checkout (`id_next.ex:76-92`). With no ref, `git grep` reads the working tree only.
- `git grep` takes several refs in one call and prefixes each match with its ref, so one process reads every lane tip.
- `mix gatehouse.lanes` already exists and runs the test lanes side by side (`packages/gatehouse/lib/mix/tasks/gatehouse.lanes.ex:3`). Root `mix.exs:78` calls it for lane sets. "Lane" means a test shard there and a branch here.
- `git merge-tree --write-tree --name-only main lane/gates` runs the repository's merge drivers. It printed a `bookkeeping merge of openspec/changes/archive/INDEX.tsv` line before its path list on this machine.

Read for D5 to D9:

- `land.sh` resets with `git checkout -q --detach origin/main` (`:6`) and nothing else, so a merge a crashed run left in progress makes that checkout fail with exit 2. It resolves a generated-only conflict by `git checkout --theirs` and the two writers (`:13-17`), and pushes through the hook (`:42`). It fast-forwards the local `main` when the push exits 0 (`:48`).
- The catch ledger (`Gatehouse.Catches`, `catches.ex:1-7`) holds one row per step run, with time, gate, step, outcome, seconds and commit. From 2026-11-01 to 2026-11-05, the `prepush` rows give `affected` 28 failures in 92 runs at a mean of 671 s. `package_surface` failed 9 of 83 at 13 s, `package_repeat` 8 of 88 at 88 s, `openspec.check` 6 of 86 at 10 s, `source_rules` 4 of 81 and `sobelow` 3 of 86 at 84 s.
- `mix gatehouse.durations` prints test file durations from `Gatehouse.Tests.Store` (`gatehouse.durations.ex:4-6`), not step durations. Step durations live in the catch ledger.
- `mix prepush` already holds `Gatehouse.HeavyRun.hold/2` (`packages/gatehouse/lib/gatehouse/gates.ex:383`). `hold/2` sets `GATEHOUSE_HEAVY_RUN` for its OS children, which run inside it and do not wait (`heavy_run.ex:9-11`, `:23-35`).
- `run_with_ledger/3` reports a step `:earlier` when `_build/prepush.passed` records it passed on a tree this one cannot have changed for it (`gates.ex:425-446`). The hook's `mix prepush` on the commit the landing just gated finds every step there.
- Prepush already runs static steps side by side and starts test stages only after them. A static failure skips `affected`, as in the logged summary `1 failed, 3 skipped: package_surface, affected, package_repeat, test.quarantine`. `affected` waits for every partition before it reports. One log shows two Docker tier partitions running 13 minutes after the rest finished.

## Goals / Non-Goals

**Goals:** an id answer no unlanded lane already holds; one command that says which lanes drift and how far.

**Non-Goals:** reserving ids; landing or deleting lanes.

## Decisions

### D1. One reader of unlanded lanes

`Gatehouse.Branches.unlanded(root)` returns each lane's ref, tip commit and tip time, for refs under the configured prefix whose tip `main` does not hold. The id allocator and the report both call it, so "which lanes count" has one answer. A local branch and its remote twin at one tip count once.

### D2. The allocator greps lane tips in one call

`declared/3` passes the unlanded tips to the same `git grep`, so the taken set is the union of the checkout's headings and every lane's. Its output names the lane that holds the highest id when that lane is not the checkout's own branch, so the reader sees why the answer jumped. Allocation stays monotonic, and nothing is reserved. Alternative: a reservation file on `main`. Rejected, because a reservation needs a push before the id can be used, and the race moves to the push.

### D3. The report reads, and prints commands

`mix gatehouse.branches` prints one row per unlanded lane: ref, age in hours, ahead, behind, conflicting paths from `merge-tree --name-only`, and the change directories under `openspec/changes/` that the lane holds and `main` lacks. A lane past `stale_after_hours` is marked `stale`. Landed lanes are a count and a printed `git branch -d` list. The command exits 0, since drift is a fact for a person to act on and blocks no commit. The conflict count reads only the path list after the tree id, so a merge driver's own lines do not count.

### D4. The name

The command is `mix gatehouse.branches`, with no root alias. `gatehouse.lanes` already means test shards, and `mix lagrange.lanes` is the worktree table of `ship-a-lane-in-one-command` (`coding-loop/FR-258`), so this report names branches, and its output points to `mix lagrange.lanes` for worktrees. Alternative: name the task `gatehouse.lanes.report`. Rejected, because it would make one word name two things inside Gatehouse.

### D5. The landing worktree resets to a known state

Before each lane, `Gatehouse.Land` runs `git merge --abort` when `MERGE_HEAD` exists, then `git reset --hard`, `git clean -fd` without `-x` so ignored `deps` and `_build` stay, `git fetch`, and `git checkout --detach <remote>/main`. Each command is a no-op on a clean worktree, so a crash at any point converges on the next run. A lane whose tip the fetched `main` holds is `already` and costs nothing. The worktree comes from `branches: [landing:]`, created by `mix gatehouse.worktree add` when absent. The checkout with `main` checked out comes from `git worktree list --porcelain`, not a path in a script.

### D6. One lane at a time, not a batch with bisect

A batch lands every lane in one push gate and bisects on failure. One at a time runs a push gate per lane. One at a time wins on today's numbers.

- `affected` failed 28 of 92 prepush runs since 2026-11-01. At that rate a batch of four passes about one time in four (0.7^4 is 0.24). Most batches would bisect.
- A bisect of four costs two or three more full gates, close to the four gates one at a time costs, and it starts only after the first gate has failed.
- A flaky failure during a bisect blames the wrong lane, and `spend-fewer-heavy-runs` shows a supposed flake that was a real race. One at a time blames the lane whose tree failed.
- One lane's `affected` set is its own diff's tests, smaller than a batch's union.
- A passing lane lands at once, so the next lane's gate runs on the tree it will join.

The 28 failures count runs, not lanes, so reruns of one broken lane inflate the rate. The choice holds at half that rate, since a batch of four then still fails half the time. Rejected: a batch with bisect, for the reasons above.

### D7. No preflight list; the push gate is the preflight

`land.sh`'s preflight bought two things. It ran static steps without the push's SSH connection open, and it ran the ops tests before the Docker tiers. The landing runs `mix prepush` itself, not inside `git push`, so the first is gone. The gate list already runs every static step first and side by side (`testing/FR-939`), so a static failure already ends the gate in seconds and a hand list adds nothing. The second becomes fail-fast. Under the landing, `Gatehouse.Gates.run/2` ends at the first failed step, and `affected` ends at its first partition that fails after its retry, stopping the partitions still running. A red ops partition then ends the lane in minutes, not after the slowest Docker tier. Alternative: order steps by the ledger's failure rate per second. Rejected for now, because static steps run side by side and partitions in parallel, so order changes nothing until a step waits for a slot. The ledger columns above are enough to add it if one does.

### D8. The lock spans the gate and the push

For each lane, `Gatehouse.Land` wraps `mix deps.get`, the push gate and `git push` in `Gatehouse.HeavyRun.hold("mix lagrange.land LANE", ...)`. The prepush inside and the hook's prepush under `git push` are its children, so they run inside the hold and do not wait on it. The merge and the conflict writers run outside it, since they are cheap. The lock frees between lanes, so another checkout's heavy run can take a turn in the gap. When `make-the-gates-agree` lands the recorded pass (`testing/FR-940`), the hook reads that record. Until then, the hook's prepush finds every step `:earlier` on the same tree.

### D9. Conflicts, pushes and the verdict

A conflicted path that matches a row of the generated table (`make-the-gates-agree` D7) is resolved by taking `main`'s side and running the row's writer on the merged tree. That covers `openspec/specs/obligations.lock` (`mix gatehouse.openspec.lock --write`, `.gatehouse.exs:46`) and `openspec/changes/archive/INDEX.tsv`. Any other path refuses the lane with `git merge --abort`. The command is Elixir, so no shell dialect decides which branch runs. A push the remote rejects as non-fast-forward is retried once from the new `main`, gate included, and then refused. After the last lane, `git ls-remote` must name a commit this run pushed before the checkout on `main` is fast-forwarded with `--ff-only`, and only when `git status --porcelain` there is empty. The last line reads `land: exit 1 (a lane was refused): lane/a landed 1a2b3c4, lane/b conflict 3 paths, lane/c already`. A caller that pipes through `tail` still sees the code and its meaning.

### Enforcement

FR-1027 to FR-1029 by `Gatehouse.Land`'s tests over a scratch repository with a bare remote, a fake gate list and a stub writer. FR-1023 by `IdNext`'s tests over a scratch repository with lane branches; FR-1026 by `Gatehouse.Branches`'s tests over the same repository. `testing/FR-298` keeps holding the allocator's cited-id rule.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.OpenSpec.IdNext` | Extended: lane tips join the declared set. |
| `Gatehouse.OpenSpec.CitedIds` | Kept as it is; cited ids stay the checkout's. |
| `mix gatehouse.lanes` | Kept as the test-lane runner; not reused for branches (D4). |
| `git merge-tree --write-tree` | Adopted for the conflict count; no worktree touched. |
| scratch `land.sh` | Replaced. Its merge, regeneration and fast-forward steps carry over. Its preflight list and shell do not. |
| `Gatehouse.HeavyRun.hold/2` | Reused around each lane's gate and push. |
| `run_with_ledger/3` pass ledger | Reused, so the hook's prepush finds the landing's passes. |
| The generated table (`testing/FR-1007`) | Reused to decide which conflicts a writer resolves. |
| `mix gatehouse.worktree` (`testing/FR-1024`) | Reused to create the landing worktree. |
| `mix gatehouse.durations` | Not used. It reads test files, not steps (D7). |

## Risks / Trade-offs

- [A lane nobody will land holds ids forever] → It does, until someone deletes it, and the report flags it as stale. A skipped id costs nothing.
- [A merge driver is slow or writes] → The report runs one `merge-tree` per unlanded lane, 15 today. A driver that writes outside the object store is a driver bug the report surfaces.
- [One gate per lane is slower when every lane is green] → On a green day, four lanes cost four gates instead of one. The fail-fast mode and the per-lane `affected` scope cut each gate, and on today's failure rate the batch costs about as much.
- [Fail-fast hides a second failure] → The verdict names the first, and the next landing finds the second. A full `mix prepush` outside a landing still reports every failure.
- [A lane depends on another lane] → A lane that contains another's commits lands both. A lane that needs another without containing it fails its own gate and is refused, which is the right verdict.
- [A remote lane is stale locally] → The report reads the refs the last fetch left and prints the fetch time of the remote.

## Migration Plan

Land in Lagrange. Products take it through their pin. Rollback is a revert.

## Open Questions

- Whether the alias `lagrange.land` stays or follows `remove-confusing-names`. They change no behaviour.
