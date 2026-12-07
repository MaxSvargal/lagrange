## Why

The owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's proposals to bring a precommit on loop host 217 to 5 to 10 minutes by performance work,
not by limiting loops. On 2026-12-07 a loop precommit on 217 took 26 to 45 minutes, and six static steps took most of
it. Several slots judge trees on the same main base, so most files they read are the same blobs, yet each slot
recomputes them (`## Evidence`).

## Evidence

- Step rows of the 40 precommit logs written since 2026-12-06 in `~/loops/_loop/gates/` on loop@217 (read 2026-12-07):
  `source_rules` ran 33 times, 805 s on average, 1540 s at most; `registries` 28 times, 401 s; `boundary.packages` 26
  times, 547 s, 2984 s at most; `package_surface` 28 times, 262 s; `text` 33 times, 203 s; `role_render` 4 times,
  134 s. The orchestrator's sample of the same day gives `source_rules` 800 s, `registries` 420 s, `package_surface`
  365 s, `text` 256 s, `boundary.packages` 189 s, `role_render` 127 s.
- No tree was judged twice in that sample, and a tree judged again is answered from the step key store already:
  `fd0383a1-precommit-cebc92f-1.log` shows `source_rules cached a6897d9037d5` and `text cached 7a98420a10d6`. The loop
  slots and the task gate snapshots are worktrees of `~/loops/lagrange`, so they share one step store
  (`.git/lagrange-test-steps`, 22357 keys) and one portable scan cache (`.git/gatehouse/source_cache`). Whole-step keys
  cannot help here: `source_rules` declares no `paths:`, `reads:` or `tree:` and `actor: true`
  (`packages/gatehouse/lib/gatehouse/steps.ex:269`), so its key is the whole tree and the base.
- The reuse that can help is per file, and it leaks. A portable scan is kept as one file per scan, rewritten whole by
  each save with only the entries that run used (`packages/gatehouse/lib/gatehouse/source_cache.ex:13`, `:35`,
  `save_shared/3` at `:318`). On 217 the `Gatehouse.Registries.Source` file is 20772846 bytes; two slots on two trees
  each overwrite it with their own entries, so the next run on the other tree scans the files the last save dropped.
- `text` reads every text file on every run (`Gatehouse.Text`, no `SourceCache` call), and `package_surface` keeps its
  per-file facts per checkout root (`packages/gatehouse/lib/gatehouse/package_surface.ex:1440`, no `portable: true`),
  so neither reuses another tree's work.
- The shared cache on 217 holds 12 `Gatehouse.SourceCacheTest-*` files: the module's own tests write into the
  repository's real cache.

## Open changes matched

- `make-the-check-host-judge-each-tree-once` (draft): keeps a green verdict of a whole tree, gate and main tip on the
  check host's lane gate (`deployment/FR-1680`). It answers a tree judged again; this change reuses the unchanged files
  of a different tree. Not extended: another unit (a file, not a tree), another capability and another code base
  (`Gatehouse.SourceCache`, not `lagrange-lane-gate`).
- `check-the-step-cache-cold-only-with-prepush-all` (approved, cited, not edited): per-blob verdicts of the
  `source_rules` rules that judge one file (`gates/FR-071`) and `mix prepush --all` as the cold oracle
  (`gates/FR-073`). This change keeps both: the entries it shares are the same portable scans, and under
  `GATEHOUSE_ALL` no entry is read.
- `record-each-passed-test-file-and-share-one-store` (approved, cited): `deployment/FR-263` links a clone's six stores
  to the repository's one store. The portable scan cache is a seventh; this change puts it beside them.
- `record-one-verdict-per-tree` (approved) and `speed-up-the-dev-loop` (in progress): whole-tree verdicts and test
  passes; no per-file scan reuse.

## What Changes

- **`testing/FR-2050`: a portable scan is a content-addressed entry that no other run's save removes.** A save adds
  its new entries to what the shared file holds instead of replacing it, and drops only entries no run read for a
  week. The shared directory sits beside the repository's pass store (`Gatehouse.Tests.Store.beside/2`), so every
  clone, slot and seat that shares the pass store through `GATEHOUSE_PASS_STORE` or `lagrange-pass-links` shares the
  scans; `lagrange-pass-links` links it as the seventh store.
- **`testing/FR-2051`: `text` and `package_surface` judge each file through a portable scan.** The Cyrillic lines of a
  text file and the facts of a package file are portable scans keyed by the blob, so a tree that differs from a judged
  one in N files scans N files. The verdict equals a cold run's.
- **`testing/FR-2052`: each step row says how many scans it reused.** A step that fetched scans prints `scans R/N
  reused` in its row, and its `gate_step` event carries both counts.
- A measurement task on 217 records, per slow step, where its time goes once these land, and names the next cut.

## Non-Goals

- New whole-step keys, or keys per project: `testing/FR-1345` and `testing/FR-1125` stand.
- A cold `mix prepush --all`: it reads no cached scan, as `gates/FR-073` and `GATEHOUSE_ALL` say today.
- Load: `steady-by-default-and-judge-overload-by-pressure`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-2050` to `testing/FR-2052`.

## Metric

- `precommit_static_step_seconds_on_217`: the sum of the six static steps' seconds in a loop precommit on 217, median
  over a day. 2026-12-06 to 2026-12-07: about 2350 (the averages above). Target: under 300.

## Impact

- `packages/gatehouse`: `Gatehouse.SourceCache`, `Gatehouse.Text`, `Gatehouse.PackageSurface`, the step report and
  `gate_step` events; their tests.
- `packages/lagrange_host`: `lagrange-pass-links` and `test/loop_host_pass_links_test.exs`. Reaches 217 and 178 at
  their next converge.

## Consumers

- Every gate step that fetches portable scans through `packages/gatehouse/lib/gatehouse/source_cache.ex` (`source_rules`, `registries`, and with this change `text` and `package_surface`), in every product that uses `gatehouse`: the same verdicts, fewer files scanned.
  - Cost: the shared scan file grows to the union of the trees judged in a week.
  - Escape hatch: the `:cache_dir` override, or a scan fetched without `portable: true`, keeps the scan per root.
- The loop host role: one more linked store per clone at converge.
