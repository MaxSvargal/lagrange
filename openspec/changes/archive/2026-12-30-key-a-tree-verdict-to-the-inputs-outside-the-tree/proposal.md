## Why

The verdict record (`Gatehouse.Verdicts`, `testing/FR-1033`) keys a gate verdict by the tree it judged, and every reuse path reads it through `Gatehouse.Verdicts.fetch/3`: the commit gate (`testing/FR-1344`, `packages/gatehouse/lib/gatehouse/commit_gate.ex:37`), `mix precommit` (`packages/gatehouse/lib/gatehouse/gates.ex:1184`), `mix gatehouse.passed`, `mix gatehouse.lane.push` and the staging gate. A green verdict is then reused for its tree even when what decided it lies outside the tree and has changed since:

- the checkout's `mix.lock` on disk, which the installed `deps/` follow;
- the gate settings as evaluated: `.gatehouse.exs` may read the environment (RESHER's reads `RESHER_BASE_REF` and `RESHER_LOOP_PUSH`), and extension `defaults/0` come from code;
- the Lagrange pin: the gate code itself, which for a product lives in `deps/lagrange` or under `LAGRANGE_PATH`, outside the tree;
- the environment that changes what a gate judges: the Elixir and OTP releases and the knobs `GATEHOUSE_ALL`, `GATEHOUSE_CLOSURE`, `GATEHOUSE_FLAKE_BUDGET`, `GATEHOUSE_TIERS`, `GATEHOUSE_TIME_BUDGET` and `GATEHOUSE_WARNS_AHEAD` (`Gatehouse.Config.knobs/0`).

A green judged under one of these is a wrong green under another: the person commits on a pass that no gate gave.

Searched first (`mix gatehouse.openspec.related "verdict cache tree inputs digest key reuse"`): `key-a-verdict-to-the-state-its-steps-read` (approved, `gates/FR-1593`) keeps a red caused by worktree state from sticking and lists re-judging a green as a non-goal; `key-each-gate-step-on-its-own-inputs` keys the step cache (`testing/FR-1186`), which already holds the Elixir and OTP releases and the gate code, but not the tree verdict. This change covers the green the first leaves out, at the tree verdict the second does not reach.

## What Changes

- **`gates/FR-1594`: a tree verdict stands only under the inputs it was recorded with.** `Gatehouse.Verdicts.record/2` adds `inputs`, one digest of the four inputs above, to every row. `Gatehouse.Verdicts.fetch/3` returns a tree's last verdict only when its `inputs` equals the digest of the reader's checkout; otherwise the tree has no verdict and the gate runs. A row without `inputs` (written by a host or seat script, or before this change) is read as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `gates/FR-1594`, beside `testing/FR-1033` and `testing/FR-1344`, whose rule "the hook SHALL use a verdict the record already holds on the staged tree" it narrows to a verdict of the same inputs. `gates/FR-1593` is unchanged.

## Non-Goals

- The step cache key (`testing/FR-1186`, `testing/FR-1343`): it already reads the releases and the gate code.
- Rows written outside Elixir (`priv/mix/gate_slot.exs`, the loop host's `lagrange-mix`): they keep writing rows without `inputs`, read as today.
- Worktree state a step reads beyond these inputs: `gates/FR-1593`.

## Metric

- Green verdicts reused for a tree under other inputs: not counted today; target 0. Falsified by a row whose `inputs` differs from the reader's digest and that `fetch/3` returns.

## Impact

- `packages/gatehouse/lib/gatehouse/verdicts.ex` (the digest, `record/2`, `fetch/3`).
- Test: `packages/gatehouse/test/gatehouse/verdict_inputs_test.exs` (new).
- Package `gatehouse`; no app, resource or other package changes.

## Consumers

- `packages/gatehouse/lib/gatehouse/commit_gate.ex`, `packages/gatehouse/lib/gatehouse/gates.ex`, `packages/gatehouse/lib/mix/tasks/gatehouse.passed.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex`, `packages/lagrange_loop/lib/lagrange/loop/staging.ex`: every reader of `fetch/3`.
  Cost: a tree judged under other inputs runs its gate once more; its step keys make the steps whose inputs did not change `cached`.
  Escape hatch: none needed; the rerun is the gate the person would have run.
