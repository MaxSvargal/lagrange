## Context

Two caches already serve a gate: the step key store (`Gatehouse.StepKey`, whole-step passes, beside the pass store)
and `Gatehouse.SourceCache` (per-file scan results). On 217 every loop slot and task gate snapshot is a worktree of one
checkout, so both are already shared by the slots of a repository. The step key cannot match across two trees for a
step that reads the whole tree, so the per-file scan cache is where two slots on one base can share work.

## Decisions

- **D1. Merge on save, prune by age.** A shared save reads the file on disk, adds this run's new entries and writes the
  union atomically (`Gatehouse.AtomicFile`). An entry carries the time a run last read it, rounded to the day so a read
  does not force a write; an entry unread for a week is dropped at a save. A lost race costs one cold scan of the
  entries the other writer added, never a wrong verdict, as today. Chosen over one file per entry: 711 scan files of
  `source_rules` alone times thousands of blobs would put millions of inodes on a host disk that is 93% full.
- **D2. Beside the pass store.** The shared directory becomes `Gatehouse.Tests.Store.beside(store, "source_cache")`,
  which already follows `tests: [store:]` and `GATEHOUSE_PASS_STORE`. The git common dir location is read once as a
  fallback during the move, so the first run after the change is not cold.
- **D3. Only bytes-only scans are portable.** `text`'s scan returns the Cyrillic lines of one file's bytes; the
  allowlist and the unused-entry findings are applied after, over all scans. `package_surface`'s `scan/1` takes the
  source alone; its task checks that before it sets `portable: true`.
- **D4. Counts, not a profile.** The row's `scans R/N reused` comes from `SourceCache.fetch/5`'s hit and miss counts per
  step, the same per-step accounting `Gatehouse.StepCpu` keeps.

## Evidence

- `packages/gatehouse/lib/gatehouse/source_cache.ex:283` to `:325`: `shared_store/1`, `common_store/1` and
  `save_shared/3`; a save writes the whole file and `drop_superseded/1` removes the other owners' files.
- `ls ~/loops/lagrange/.git/gatehouse/source_cache` on 217, 2026-12-07: 711 `Gatehouse.SourceRules-*`, one
  `Gatehouse.Registries.Source-*` of 20772846 bytes, 12 `Gatehouse.SourceCacheTest-*`.
- `df -T ~/loops` on 217: ext4, 93% used.

## Risks / Trade-offs

- [a scan that is not a function of the bytes alone is marked portable] -> a stale verdict; `mix prepush --all` reads
  no cached scan and names the key defect (`gates/FR-073`).
- [the merged file grows] -> bounded by a week of trees; the row's counts show it.

## Forward review

### Related changes

- `make-the-check-host-judge-each-tree-once` (draft): whole-tree green verdicts on the check host; complementary.
- `check-the-step-cache-cold-only-with-prepush-all` (approved): `gates/FR-071` per-blob verdicts and the cold
  `mix prepush --all`; this change stores those entries so other trees keep them.
- `record-each-passed-test-file-and-share-one-store` (approved): `deployment/FR-263`, the linked stores this joins.
- `steady-by-default-and-judge-overload-by-pressure` (draft): the load half of the same step times.

### Options

Two-way door: the cache is rebuilt by any cold run.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Merge on save, prune by age | one module | file grows with trees per week | a lost race costs a cold scan | ~120 |
| One file per entry | one module | millions of inodes | disk at 93% on 217 | ~150 |
| Keep as is, more slots per base | none | none | the measured 2350 s stay | 0 |
| Choice: merge on save | | | | |

Switch if: the merged file passes 200 MB or its load shows in the row; then shard it by blob prefix.

### Load and time budget

A save reads and writes one file per scan: 20 MB for `registries` on 217, under a second against minutes of
scanning.

### Complexity

A save is O(entries held plus entries added); a fetch stays O(1) per file.

### Resource bounds

Entries unread for seven days are dropped; nothing else grows.

### Recursion and re-entry

n/a: a scan does not call a gate.

### Failure and degraded mode

An unreadable or torn shared file is ignored and the run scans cold, as today.

### Security and tenancy

The store sits in the repository's pass store, written by the accounts that already write it; no tenant data.

### Public interface

`Gatehouse.SourceCache.fetch/5` keeps its signature; the row and the `gate_step` event gain two counts.

### Observability

`scans R/N reused` in each row and `scans_reused`, `scans_total` in each `gate_step` event.

### Second and third step

Task 4.1 names the next cut per step, for example a portable scan in `boundary.packages` or `registries`'s
judgement.

## Open questions

- None.
