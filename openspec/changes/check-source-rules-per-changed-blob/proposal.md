## Why

The tree analysis steps of `precommit` (`source_rules`, `tree_guards`, `registries`, `gettext`, `boundary.packages`, `prompt_names`) read the whole tree on every run in a fresh worktree, although a lane commit changes a handful of files. They are the largest cost and the largest source of step flakes in the gate. A step pass is keyed by the whole tree closure (`packages/gatehouse/lib/gatehouse/step_key.ex:35`), so one changed file invalidates all of it. Evidence below. The blob sha of each file is free (`git ls-files -s`), and keyed by blob most of the work is a cache hit.

## Evidence

All MEASURED 2026-11-21 from `~/.claude/orchestrator/research-checks-speed-1121.md` (dev1 `.git/gatehouse/events.jsonl`, gate_step events, 2026-11-14 to 2026-11-21, 8 days; dev1 runs at load 21-30 on 16 cores, so figures are about 1.5-2x an idle host):

- Step time over 8 days: `source_rules` 104.6 h (median 216.7 s, p90 802 s), `gettext` 89.5 h (277 s), `registries` 81.9 h (170 s), `tree_guards` 81.5 h (117 s, p90 784 s), `prompt_names` 70.2 h (43 s), `boundary.packages` 63.7 h (127 s). Together 491 h, about 61 h a day.
- Precommit: 1646 runs (1169 passed, 477 failed, 29%), 206 a day; passed median 179 s, p90 858 s. About 100 s of the 179 s median is these steps.
- Step flakes (`step_flake`): `gettext` 39, `tree_guards` 26, `source_rules` 24, `registries` 20, `boundary.packages` 19. Step reds: `source_rules` 150, `tree_guards` 140, `gettext` 129, `boundary.packages` 69.
- Gate logs: 2127 precommit runs, median sum of steps 699 s, median longest step 157 s, p90 longest 831 s.

Estimate (not measured): about 100 s wall per precommit, about 340 wall minutes and about 2200 seat minutes a day. One cold and one warm run of each step on the idle check host are to be measured before approval.

## What Changes

- A per-file step (`source_rules`, `tree_guards`, `prompt_names`) keeps its verdict per (blob sha, rule set hash, tool version) in a cache in the git common dir, shared by all worktrees of the repository, and checks only the files whose key has no entry (`gates/FR-071`).
- A whole-tree step (`registries`, `boundary.packages`) keys its pass by the inputs it reads, so a change that touches none of them reuses the pass. `gettext` extracts only when a file with gettext calls changed (`gates/FR-072`).
- A cold run in `prepush` ignores the cache and stays the oracle (`gates/FR-073`).

## Non-Goals

- Changing what any rule checks or its verdict.
- A cache for steps that do not read the tree (formatting, compile, tests).

## Impact

`packages/gatehouse` (step keys, step cache), the step definitions of the six steps.

## Consumers

- Lagrange's own precommit, on a one-file commit: the six steps check that file and its dependents, not the tree (`packages/gatehouse/lib/gatehouse/step_key.ex`).
  Cost: a cache directory in the git common dir; a stale cache could give a wrong green, so the cold `prepush` run guards it.
  Escape hatch: `--no-step-cache` runs the steps cold.
- RESHER's precommit, on a lane commit that touches a few files: the same steps over the same cache (`packages/gatehouse/lib/gatehouse/steps.ex`).
  Cost: the first run in a fresh clone is cold.
  Escape hatch: the same.
