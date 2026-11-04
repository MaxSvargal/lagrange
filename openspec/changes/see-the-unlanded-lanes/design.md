## Context

See proposal.md, Why. Read at `62429c6f`:

- `IdNext.next/4` takes the maximum of ids declared in tracked spec headings and ids cited in source, plus one (`id_next.ex:31-43`). `declared/3` runs `git grep -h -E '^###[[:space:]]+Requirement:' -- 'openspec/*spec.md'` in the checkout (`id_next.ex:76-92`). With no ref, `git grep` reads the working tree only.
- `git grep` takes several refs in one call and prefixes each match with its ref, so one process reads every lane tip.
- `mix gatehouse.lanes` already exists and runs the test lanes side by side (`packages/gatehouse/lib/mix/tasks/gatehouse.lanes.ex:3`). Root `mix.exs:78` calls it for lane sets. "Lane" means a test shard there and a branch here.
- `git merge-tree --write-tree --name-only main lane/gates` runs the repository's merge drivers. It printed a `bookkeeping merge of openspec/changes/archive/INDEX.tsv` line before its path list on this machine.

## Goals / Non-Goals

**Goals:** an id answer no unlanded lane already holds; one command that says which lanes drift and how far.

**Non-Goals:** reserving ids; landing or deleting lanes.

## Decisions

### D1. One reader of unlanded lanes

`Gatehouse.Branches.unlanded(root)` returns each lane's ref, tip commit and tip time, for refs under the configured prefix whose tip `main` does not hold. The id allocator and the report both call it, so "which lanes count" has one answer. A local branch and its remote twin at one tip count once.

### D2. The allocator greps lane tips in one call

`declared/3` passes the unlanded tips to the same `git grep`, so the taken set is the union of the checkout's headings and every lane's. Its output names the lane that holds the highest id when that lane is not the checkout's own branch, so the reader sees why the answer jumped. Allocation stays monotonic, and nothing is reserved. Alternative: a reservation file on `main`. Rejected, because a reservation needs a push before the id can be used, and the race moves to the push.

### D3. The report reads, and prints commands

`mix gatehouse.branches`, aliased `mix lagrange.lanes`, prints one row per unlanded lane: ref, age in hours, ahead, behind, conflicting paths from `merge-tree --name-only`, and the change directories under `openspec/changes/` that the lane holds and `main` lacks. A lane past `stale_after_hours` is marked `stale`. Landed lanes are a count and a printed `git branch -d` list. The command exits 0, since drift is a fact for a person to act on and blocks no commit. The conflict count reads only the path list after the tree id, so a merge driver's own lines do not count.

### D4. The name

The task asks for `mix lagrange.lanes`. `gatehouse.lanes` already means test shards, so the module and the Gatehouse task say `branches`, and only the root alias says `lanes`. `remove-confusing-names` can settle the alias. Alternative: name the task `gatehouse.lanes.report`. Rejected, because it would make one word name two things inside Gatehouse.

### Enforcement

FR-1023 by `IdNext`'s tests over a scratch repository with lane branches; FR-1026 by `Gatehouse.Branches`'s tests over the same repository. `testing/FR-298` keeps holding the allocator's cited-id rule.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.OpenSpec.IdNext` | Extended: lane tips join the declared set. |
| `Gatehouse.OpenSpec.CitedIds` | Kept as it is; cited ids stay the checkout's. |
| `mix gatehouse.lanes` | Kept as the test-lane runner; not reused for branches (D4). |
| `git merge-tree --write-tree` | Adopted for the conflict count; no worktree touched. |

## Risks / Trade-offs

- [A lane nobody will land holds ids forever] → It does, until someone deletes it, and the report flags it as stale. A skipped id costs nothing.
- [A merge driver is slow or writes] → The report runs one `merge-tree` per unlanded lane, 15 today. A driver that writes outside the object store is a driver bug the report surfaces.
- [A remote lane is stale locally] → The report reads the refs the last fetch left and prints the fetch time of the remote.

## Migration Plan

Land in Lagrange. Products take it through their pin. Rollback is a revert.

## Open Questions

- Whether the alias stays `lagrange.lanes` or follows `remove-confusing-names`. It changes no behaviour.
