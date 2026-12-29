## Why

Owner 2026-12-22, about repair prompts of 259-289 thousand tokens (translated): "This is inadequate and must not happen! Work through the context engineering."

MEASURED 2026-12-22 on host 178, database `lagrange_loop_gate`, events `kind=turn`, field `start_context`: ordinary first prompts open at p10/p50/p90 24k/28k/35k tokens; every `repair-main` first and continue prompt at 286-290k (max 327k), so 16 repair changes stopped in 24 hours before their first tool call. The prompt of `repair-main-a948e4842-2` was 292,012 characters, 288,876 of them the section "Branch log since the base:" with 3766 commits.

The loop started from `origin/green` (`coding-loop/FR-261`), which had not moved since 2026-12-07 and was 3997 commits behind main; a generated repair change is absent on both refs, so it always counted as "the same". The handoff (`packages/lagrange_loop/lib/lagrange/loop/handoff.ex:40`) then inlined the whole log from there. The same prompt's check command named `31m/home/gate/prepush/resher/test/...`, a colour code and the proving host's path, so it could not run.

## What Changes

- **A loop on main starts from main.** `coding-loop/FR-261` no longer cuts from or merges `origin/green`. The landing still proves its merged tree.
- **Every part of a prompt is bounded where it is built** (`coding-loop/FR-279`, `coding-loop/FR-033`): lists, logs, diffs, notes, outputs and texts are cut at a fixed size and name the command or path that shows the rest.
- **A repair task reads as the repository's own** (`coding-loop/FR-10471`): no colour codes, repository paths, each failing file named once.
- Superseded in open changes, for the orchestrator to carry at their archive: `start-from-green-only-while-dependencies-match` (all of it: its `coding-loop/FR-261/S3` holds here with main as the start), `testing/FR-1189` in `stabilize-the-loop-and-main-gate` (the invariant "cut from `green` or an ancestor of it" is gone and S3 starts from main), `coding-loop/FR-298/S7` in `pin-each-loops-inputs-at-its-start` (no merge of `origin/green` exists), `coding-loop/FR-2067` in `end-a-coder-turn-at-its-own-tests` (more than three findings share 6000 characters).

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-261` modified, `coding-loop/FR-10471` added.
- `coder-sessions`: `coding-loop/FR-033` and `coding-loop/FR-279` modified.

## Non-Goals

- The other readers of `origin/green`: the code follow, the health pass, the landing, staging and the pin raise.
- A larger `session_tokens`, a new setting, or a module that trims a finished prompt.

## Impact

- `lagrange_loop`: `git.ex`, `runner.ex`, `plan_run.ex`, `handoff.ex`, `prompt.ex`, `finish.ex`, `main_repair.ex`, `review.ex`, `review/weekly.ex`, `turn/answer.ex`, `turn/conflict.ex`, `stand/world.ex` and their tests.
- Live check on 178: `start_context` of the next `repair-main` turn is under 40000.
