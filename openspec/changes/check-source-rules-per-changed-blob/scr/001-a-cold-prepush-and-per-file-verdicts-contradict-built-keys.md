# SCR-001: gates/FR-071 and gates/FR-073 contradict the step keys prepush already uses

Status: accepted

Recommended: accept option (a); it keeps every built reuse, makes the `mix prepush --all` run the cold oracle it already is, and narrows the per-file cache to the scans whose result is a function of one file's bytes.

<!-- Written by the lane lane/mac-blobrules-1205, which found the contradiction before task 2.1. -->

## Trigger

Signature: contradiction
Criterion: `gates/FR-071`, `gates/FR-073`
Iterations affected: 2 (the stop of 2026-11-26 recorded in tasks.md; lane/mac-blobrules-1205, tasks 2.1, 2.2, 3.1)
Cost to date on this criterion: $0.00

## Current text

> `gates/FR-071`: `source_rules`, `tree_guards` and `prompt_names` SHALL key each file's verdict by (blob sha, rule set hash, tool version), SHALL keep the verdicts in a cache in the git common dir shared by the worktrees of a repository, and SHALL check only the files whose key has no entry. The step verdict SHALL equal the verdict of a cold run over the same tree.

> `gates/FR-072`: [...] `gettext` SHALL extract only when a file with gettext calls changed. [...]

> `gates/FR-073`: `prepush` SHALL run the steps of `gates/FR-071` and `gates/FR-072` without the cache. A warm verdict that differs from the cold verdict of the same tree SHALL be recorded as a key defect.

## Why the loop cannot satisfy it

- `gates/FR-073` against `testing/FR-1345` (built in `Gatehouse.Gates.run_with_ledger/3`, graded by `step_key_reuse_test.exs`): `mix prepush` reports a step whose input key holds a pass as `cached`. It also contradicts `testing/FR-1125`, `FR-1289`, `FR-1290` and `FR-1426/S3`: `prepush` skips a package of `boundary.packages` and `gettext` whose hash holds a pass, and only `mix prepush --all` runs them all. A cold `prepush` puts about 25 package compiles and 23 extracts back on every push.
- `gates/FR-071` asks for a per-file verdict and a verdict equal to a cold run. A per-file verdict cannot give it where a file's verdict depends on other files: `prompt_names` judges a line by whether the task or path it names exists (`Gatehouse.PromptNames.check/2`), `new_exports` and `test_integrity` read callers and the diff, and `tree_guards` runs ExUnit modules with no per-file verdict (it already reruns only the guards whose closure holds no pass, `testing/FR-1119`). What can be cached per blob is a scan whose result is a function of one file's bytes: the matcher lines of `Gatehouse.SourceRules.lines/4`, from which every rule built on it computes its verdict anew each run.
- `gates/FR-072`'s `gettext` is keyed per package (`testing/FR-1290`): a package extracts when any file under its `lib/` or `priv/gettext/` changed, not only a file with gettext calls. That is wider than the text, never a wrong green.

## Proposed text

Option (a), recommended:

> `gates/FR-071`: The matcher lines of a source rule, and any source scan whose result is a function of one file's bytes, SHALL be cached by (blob sha, rule set hash, tool version) in a cache in the git common dir shared by the worktrees of a repository, and a run SHALL match only the files whose key has no entry. Each rule SHALL compute its verdict from those lines on every run, so the step verdict equals the verdict of a cold run over the same tree. `tree_guards` and `prompt_names` keep their step keys (`testing/FR-1119`, `testing/FR-1343`).

> `gates/FR-072`: `registries` and `boundary.packages` SHALL key their pass by the blobs of the file globs they read, and `gettext` by the blobs of its package's sources and catalogue. A change that touches none of the inputs SHALL reuse the pass.

> `gates/FR-073`: `mix prepush --all` SHALL run every step of `gates/FR-071` and `gates/FR-072` without a held pass or a cached scan, and a step it fails whose key held a pass SHALL be recorded as a key defect and its pass dropped (`key_miss/3`).

Option (b): keep `gates/FR-073` as written, with SCRs against `testing/FR-1345` for the six steps and against `testing/FR-1125`, `FR-1289`, `FR-1290` and `FR-1426/S3` in `prepush`; `gates/FR-071` still needs (a)'s narrowing, since no per-file verdict of a cross-file rule equals a cold run.

## Interim

Built on lane/mac-blobrules-1205, consistent with both options: `Gatehouse.SourceRules.lines/4` fetches portably, keyed by blob, rule set hash and `Gatehouse.SourceRules`' own hash, and `Gatehouse.SourceCache` keeps each portable scan in `<git common dir>/gatehouse/source_cache` beside its `_build` copy (`gates/FR-034` unchanged). `step_blob_cache_test.exs` grades `gates/FR-071/S1`, `S2` and `gates/FR-072/S1`. Tasks 2.1, 2.2 and 3.1 stay open until this request is decided; `gates/FR-073/S1` has no test until then.

## Decision

By: orchestrator (process)
Date: 2026-12-05
Option: (a)
Rationale: the proposed text narrows gates/FR-071, FR-072 and FR-073 to the keys prepush already uses (testing/FR-1345, FR-1125, FR-1289, FR-1290, FR-1426/S3); `mix prepush --all` stays the cold oracle and every push keeps its built reuse. Applied to the change's spec delta under standing grant 1 (an SCR that does not change behaviour).
