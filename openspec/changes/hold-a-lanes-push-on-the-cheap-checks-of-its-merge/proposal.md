## Why

On 2026-11-25 train33 went red after 2 h 11 min on three steps of `mix openspec.check` (`docs.rules`, `bookkeeping.attributes`, `bookkeeping.debt`), caused by one commit of one lane whose own gate on the check host was green (design.md, Evidence). Trains 23 and 30 went red the same way, on `citations` and `cited ids`. No step between the lane's first commit and the train runs those checks:

- The lane gate is `precommit`, and its list (`ops/lib/gates.ex:184`) holds no `openspec.check` step. That step is only in the prepush list (`ops/lib/gates.ex:200`).
- The lane protocol names `mix gatehouse.openspec.check` (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:83`). That task runs `Gatehouse.OpenSpec.checks/0` (`packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:156`), which has no `docs.rules`, `bookkeeping.*`, `citations` or `ash sync`: the product's `mix openspec.check` (`ops/lib/gates.ex:274`) holds those. Two tasks with nearly one name, and the skill names the smaller.
- The pre-push hook would run the full check on a lane push (`packages/gatehouse/priv/githooks/pre-push:35`), but it runs only where the hooks are installed. The clone the lanes work in holds only the sample hooks, so it did not run for any of them.
- The lane's push (`mix gatehouse.lane.push`) asks for a `precommit` verdict only (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:72`).
- `mix gatehouse.handback` already merges the base into a throwaway worktree, but the lane protocol forbids it in a lane (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:79`), and its checks are the prepush or `precommit --all` (`packages/gatehouse/lib/gatehouse/handback.ex:30`).

## What Changes

- `mix gatehouse.handback --cheap` (`gates/FR-082`): the trial merge of the hand-back, then only the product's cheap checks (the `cheap:` list of `.gatehouse.exs`, the one `coding-loop/FR-455` reads; Lagrange's is `format`, `compile`, the product's full OpenSpec check, `doc_links` and the static steps of `precommit`), every one to its end. It prints each red with the fix of its step, takes no heavy seat and records a `handback-cheap` verdict for the merged tree with the base it merged.
- `mix gatehouse.lane.push` refuses a HEAD with no green `handback-cheap` verdict on a merge with the base it can fetch now (`gates/FR-083`), and prints the command.
- The lane protocol's gate section, its `references/handback.md`, the orchestrator skill's brief template (`references/lanes.md`) and the reviewer's checks name the one command, in place of the list of three and of the bridge line the orchestrator wrote in briefs by hand.

## Non-Goals

- Moving the full check into `precommit`: `catch-on-commit-what-the-push-catches` keeps it at the push on purpose.
- The cost of `mix openspec.check`: `key-each-openspec-check-on-the-paths-it-reads`.
- The per-entry cheap tier of the lander: `coding-loop/FR-455` (`prove-landings-in-measured-batches`). This change runs the same list earlier, in the lane.
- Installing the hooks: `install-git-hooks-from-gatehouse-only`.

## Metric

- Train reds per week whose only failed steps are cheap ones (steps of the `cheap:` list): 4 of 24 red Lagrange trains in the week to 2026-11-25 (trains 7c, 23, 30 and 33; the catalogue of design.md). Target 0 in the second week after landing; a week with one or more falsifies it.
- Minutes from a lane's push to the first cheap red about it: more than 131 on train33 (131 counts from the train's forming). Target under 15, at the lane's own hand-back.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-082` and `gates/FR-083` added.

## Impact

- `packages/gatehouse/lib/gatehouse/handback.ex`, `packages/gatehouse/lib/mix/tasks/gatehouse.handback.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex`, the `cheap:` list in `./.gatehouse.exs`.
- The skills `lagrange-lane-protocol`, `lagrange-orchestrator` and `lagrange-reviewer` of `packages/gatehouse_openspec/priv/claude_plugin`.
