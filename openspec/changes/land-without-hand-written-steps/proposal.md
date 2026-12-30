## Why

A landing still needs steps a person writes by hand:

- A fresh `git clone` has no `core.hooksPath`. Five commits and merges of one landing passed no hook, and nothing said so.
- `mix gatehouse.hotfix.land --dry-run` (`packages/gatehouse/lib/gatehouse/hotfix_land.ex:105`) printed the plan, not the state of each branch, and one red branch stopped the whole batch. A branch whose commit was on `main` under another hash was still named as a hand-back hours later.
- The loop's local `main` diverges when somebody pushes to the mirror during a batch review. The heal kept the base because the commits a landing makes for derived files carried no run, and two items named the one divergence.
- The `silent` item fires on a run whose coder session is alive and writing.
- `mix gatehouse.openspec.tree_check` takes the upstream of the base ref even when it is older than the ref, so a landing clone is judged on what `main` already holds.

## What Changes

- The landing commands and `mix gatehouse.lane.push` set the hooks of the clone they work in, and a landing runs the commit hook's guards over the whole range before its push (`landing/FR-010`).
- `mix gatehouse.hotfix.land BRANCH... --dry-run` answers with one line per branch; a red branch is left out and the others land; a branch is judged by patch id (`landing/FR-011`).
- Every commit a landing makes names its run, the heal takes each such commit, and one item names a base the loop cannot heal (`coding-loop/FR-12435`). It replaces the item key `unpushed:SHA` of `coding-loop/FR-10393` and the `Change:` test of `coding-loop/FR-1645`.
- A run is silent only when its session record is quiet as well (`coding-loop/FR-12434`).
- `tree_check` takes the newer of the ref and its upstream (`verification/FR-12276`).

The code is in `gatehouse` (the landing), `gatehouse_openspec` (`tree_check`, `lane.push`) and `lagrange_loop` (the heal, the `silent` item).

## Non-Goals

- A second landing command.
- Finding which commits no hook has seen: the guards run over every commit of the range.
- Splitting a batch whose tests are red under `--run-tests`.
- Merging a person's local-only commit: the item asks the person.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `landing/FR-010` (hooks and guards of the range), `landing/FR-011` (one line per branch).
- `coding-loop`: `coding-loop/FR-12435` (the heal and its one item), `coding-loop/FR-12434` (the session's record).
- `verification`: `verification/FR-12276` (the scope base).
