## 1. Merged lane trailers

- [x] 1.1 Write the land-branch cases first in `ops/test/loop_rehearsal_scope_test.exs`: a land branch that merges a lane commit carrying `Change: x` passes at `precommit`, and one whose merged commit carries no trailer still names no change; red while `Ops.LoopRehearsal` reads trailers with `--first-parent`. Then drop `--first-parent`. Verify with `cd ops && mix test test/loop_rehearsal_scope_test.exs test/gates/loop_rehearsal_test.exs`. Fault-injection plan: restore `--first-parent`; the merged-lane case fails with "names no change". Oracle: a step that passes every merge-only HEAD passes the first case and fails the no-trailer case.

## 2. The task commit subject

- [x] 2.1 Write the backtick and brace cases first in `packages/gatehouse_openspec/test/task_commit_test.exs`; red while the subject ends "first in". Then make `TaskCommit` drop `{key: value}` markers, keep backticked spans whole and drop a trailing article, preposition or conjunction. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/task_commit_test.exs`. Fault-injection plan: the word cut before this task; the case ends "first in". Oracle: a cut that drops every short word fails `coding-loop/FR-237/S1`.

## 3. The local_play lanes

- [x] 3.1 Write first in `ops/test/gates/local_play_test.exs` that every package holding a `:local_play` test has a `local_play` tier lane; red while `ops/tiers.exs` names `lagrange_host` only. Then add the lanes for `lagrange_hosting` and `lagrange_model_access` and rewrite the tier table. Verify with `cd ops && mix test test/gates/local_play_test.exs test/tier_lanes_test.exs`, and each package's `mix test --only local_play` green. Fault-injection plan: drop the hosting lane; the new test names it. Oracle: a lane list of every package passes the new test and fails `testing/FR-1188/S1`'s exact list.

## 4. The label of a control character

- [x] 4.1 Write the seed 605095 case first in `packages/lagrange_hosting/test/promoted/allocation_always_yields_a_label_test.exs`; red while the name "\b" asks for the label "\b". Then pass the slug through `Lagrange.Slug.hyphenate/1` in `Label.from_project_name/1`. Verify with `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/promoted test/lagrange/hosting/routing --seed 605095`. Fault-injection plan: return `Slug.slugify/2` as is; the case fails on "\b". Oracle: dropping the name to the filler passes "\b" and fails `from_project_name("a\bb") == "a-b"`.

## 5. Gates

- [x] 5.1 Run `mix precommit` and `mix openspec.check`. Verify both green.
