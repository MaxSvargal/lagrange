## 0. Tests first

- [ ] 0.1 Write `test/gatehouse/step_blob_cache_test.exs` (app `gatehouse`) with one test per scenario of the specs, each failing before the change and passing after.

## 1. Measure

- [ ] 1.1 Measure one cold and one warm run of each of the six steps on the idle check host and record them in `docs/agents/measurements.md` (`gates/FR-071`).

## 2. Per-blob keys

- [ ] 2.1 `source_rules`, `tree_guards` and `prompt_names` check only the files whose (blob sha, rule set hash, tool version) has no cache entry (`gates/FR-071`).
- [ ] 2.2 `registries` and `boundary.packages` key their pass by the blobs of the globs they read; `gettext` extracts only when a file with gettext calls changed (`gates/FR-072`).

## 3. Oracle

- [ ] 3.1 `prepush` runs the six steps cold; a warm and cold verdict that differ are recorded as a key defect (`gates/FR-073`).
- [ ] 3.2 Replay 50 lane trees: warm verdicts equal cold verdicts; on a one-file change the six steps take at most 20% of their cold time (`gates/FR-071`).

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
