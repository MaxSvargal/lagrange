## 0. Tests first

- [x] 0.1 Write `test/gatehouse/step_blob_cache_test.exs` (app `gatehouse`) with one test per scenario of the specs, each failing before the change and passing after.
  2026-12-05 (lane/mac-blobrules-1205): `gates/FR-071/S1`, `S2`, `gates/FR-072/S1` and `gates/FR-073/S1` (accepted text of `scr/001`), 4/4 green. `gates/FR-073/S1` was red before 3.1 (the `--all` run read the stale scan and passed).

## 1. Measure

- [x] 1.1 Measure one cold and one warm run of each of the six steps on the idle check host and record them in `docs/agents/measurements.md` (`gates/FR-071`).
  2026-12-05: measured on the workstation (load 6 to 8, 19 to 20 for the keyed `boundary.packages` runs), not the idle check host; figures in `docs/agents/measurements.md`, "From the per-blob source scans". Cold/warm s: `source_rules` 157/103, `prompt_names` 8/7, `registries` 19/12, `tree_guards` 24/9, `gettext` 84/37, `boundary.packages` 516/56.

## 2. Per-blob keys

- [x] 2.1 `source_rules`, `tree_guards` and `prompt_names` check only the files whose (blob sha, rule set hash, tool version) has no cache entry (`gates/FR-071`).
  2026-12-05: met by the built code below under the accepted text of `gates/FR-071` (source scans cached per blob, verdicts recomputed each run, `tree_guards` and `prompt_names` on their step keys); no further code.
  Interim 2026-12-05 (lane/mac-blobrules-1205), option (a) of `scr/001`: `Gatehouse.SourceRules.lines/4` fetches portably, keyed by (blob, rule set hash, `Gatehouse.SourceRules` hash), and `Gatehouse.SourceCache` also keeps each portable scan in `<git common dir>/gatehouse/source_cache`, so a fresh worktree matches only the blobs no worktree matched. Verify: `step_blob_cache_test.exs` 3/3; the 22 gatehouse files on the source cache and rules 128/128; `Gatehouse.SourceRules.run()` on this tree, 100 rules hold. Fault-injection: `lines/4` without `portable: true` / Caught-by: `gates/FR-071/S1`; no save to the common dir / Caught-by: `gates/FR-071/S1`; a key without the rule set hash / Caught-by: `gates/FR-071/S2`. Measured on the Mac at load 9-15 (not the idle host): `mix run Gatehouse.SourceRules.run()` cold 118.5 s, warm 98.2 s and 93.2 s; the rules that read whole files (`new_exports`, `test_integrity`) keep most of it. `tree_guards` and `prompt_names` untouched. Open until `scr/001` is decided.
- [x] 2.2 `registries` and `boundary.packages` key their pass by the blobs of the globs they read; `gettext` extracts only when a file with gettext calls changed (`gates/FR-072`).
  2026-12-05: met by built code under the accepted text of `gates/FR-072` (`gettext` keyed by its package's sources and catalogue, `testing/FR-1290`); no further code.
  2026-12-05: `registries` and `boundary.packages` are built (`testing/FR-1343`); `gates/FR-072/S1` graded by `step_blob_cache_test.exs` (Fault-injection: every step keyed on the whole tree in `Gatehouse.StepKey.matched/5` / Caught-by: `gates/FR-072/S1`). `gettext` is keyed per package (`testing/FR-1290`), wider than the text: `scr/001`. Open until it is decided.

## 3. Oracle

- [x] 3.1 `prepush` runs the six steps cold; a warm and cold verdict that differ are recorded as a key defect (`gates/FR-073`).
  2026-12-05, accepted text (`mix prepush --all`): `Gatehouse.SourceCache` reads no cached result under `GATEHOUSE_ALL`, which `--all` already sets and which already drops step keys and project passes; a red whose key held a pass goes through `key_miss/3`. Verify: `step_blob_cache_test.exs` 4/4, `source_rules_test.exs`, `source_rules_claim_fetch_test.exs`, `source_cache_test.exs`, `source_cache_object_id_test.exs`, `step_key_test.exs` 46/46. Fault-injection: the `GATEHOUSE_ALL` check removed from `SourceCache.cached/5` / Caught-by: `gates/FR-073/S1`. `tree_guards` under `--all` still skips a guard whose test closure holds a pass (`testing/FR-1119`); not changed here.
- [ ] 3.2 Replay 50 lane trees: warm verdicts equal cold verdicts; on a one-file change the six steps take at most 20% of their cold time (`gates/FR-071`). {tier: standard}
  2026-12-05, measured on the workstation, 5 trees in about 20 minutes (not 50), `source_rules` only: warm findings equal cold on 5/5; warm/cold time 0.66 to 0.77, also on one- and two-file changes. The 20% bound is not met; open. Figures in `docs/agents/measurements.md`, "From the per-blob source scans".

## Blocked, 2026-11-26

Stopped before 0.1; no code written. The approved text contradicts the code and other approved text:

- `gates/FR-073` against `testing/FR-1345` (approved in `make-the-commit-the-gate`, built in `Gatehouse.Gates.run_with_ledger/3`). FR-1345 requires `mix prepush` to look up the input key of every step and report a held pass as `cached`; `step_key_reuse_test.exs` grades it. FR-073 requires `prepush` to run `registries` and `boundary.packages`, whose pass is keyed that way (FR-072), without the cache.
- `gates/FR-073` against `testing/FR-1125`, `testing/FR-1289` and `testing/FR-1290` (approved in `spend-the-prepush-on-what-changed`, built) and `testing/FR-1426/S3` (built on this branch): `prepush` skips a package of `boundary.packages` and `gettext` whose hash holds a pass, and only `mix prepush --all` runs all. A cold `prepush` undoes those skips and the lane start FR-1426/S3 asserts.
- `gates/FR-071`'s key (blob sha, rule set, tool version) cannot give the verdict of a cold run, which the same requirement demands. `prompt_names` judges a line by whether the task or path it names exists (`Gatehouse.PromptNames.check/2`, `missing?/5`), so deleting the named file changes the verdict of an unchanged file. `source_rules`' rules are `check: (root -> findings)` with no per-file form, and `new_exports` reads callers in other files and the diff. `tree_guards` runs ExUnit modules over whole trees and has no per-file verdict; it already reruns only the guards whose closure holds no pass (`testing/FR-1119`).
- `gates/FR-072` is built: `registries` and `boundary.packages` declare `paths:` and `reads:` (`testing/FR-1343`, `Gatehouse.StepKey`), and `gettext` is keyed per package (`testing/FR-1290`). Only its S1 test under this change's id is missing.

Options:
(a) FR-073 names `mix prepush --all` as the cold oracle, whose `key_miss/3` already drops and names a key that held a pass for a red tree; FR-071 covers only the `source_rules` rules that judge one file alone, declared per rule, and the other rules and `prompt_names` and `tree_guards` keep their present keys.
(b) FR-073 as written, with SCRs that give up FR-1345 for the six steps and FR-1125, FR-1289, FR-1290 and FR-1426/S3 in `prepush`.
Recommended: (a); (b) puts about 25 package compiles and 23 extracts back on every prepush.
