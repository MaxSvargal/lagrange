## 1. Plan

- [ ] 1.1 Put the seven capability names and their requirement lists of the proposal to the owner as one SCR (`openspec/templates/scr.md`), with the sizes remeasured on the `main` of that day. Verify the SCR records the decision and date. Switch this change to the `lagrange` schema once it is answered, with the deltas of task 2.1.
  {no-behavior: planning only}

## 2. The move

- [ ] 2.1 After `split-the-testing-capability` task 1.1 lands the move script, run `elixir ops/scripts/move_requirements.exs FROM TO ID...` once per row of the proposal's table and commit the deltas it writes. Verify each run's `--check` exits 0 and the sizes it prints equal the table's, or the table is corrected to them. Oracle: one changed word in a moved block makes `--check` exit non-zero and name the block.
- [ ] 2.2 In a scratch worktree run `openspec archive bring-the-other-specs-under-their-bytes-ceilings --yes`, then `mix gatehouse.openspec.lock --write` and compare the sorted id and digest pairs of `openspec/specs/obligations.lock` with those on the base. Verify the two sets are equal and `mix gatehouse.openspec.bytes` reports no spec over its row. Oracle: a block re-wrapped by the script changes its digest, so the sets differ by that id.
- [ ] 2.3 For each open change that ADDs or MODIFIES a moved id, move the block to its own `specs/<capability>/spec.md` in a commit of that change. Verify `mix gatehouse.openspec.ids` reports no collision and no misfiled id. Oracle: a block left in `specs/<source>/` is reported as misfiled.

## 3. The rule and the rows

- [ ] 3.1 Add one sentence to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`, beside the sentence `split-the-testing-capability` task 2.2 adds: a requirement of a moved subject goes under `specs/<capability>/` with an id from `mix gatehouse.openspec.id_next <capability>`. Verify `mix gatehouse.doc_rules` reports no new finding.
  {no-behavior: one sentence of a skill reference; no logic}
- [ ] 3.2 In the archive commit, write each new capability's Purpose and `bytes.ceiling` row at its size rounded up, lower the source rows with `mix gatehouse.openspec.bytes --write`, and add the `coding-loop` row at its size after the changes that define it have archived. Verify `mix gatehouse.openspec.bytes` reports no spec over its row and none without one. Oracle: an archive without a row leaves a spec with none, which the command reports.

## 4. Retire the duplicate

- [ ] 4.1 Remove `openspec/changes/split-the-gates-out-of-the-testing-capability/` and replace its name in `list-the-persons-decisions-from-the-repository` (design.md, proposal.md) and `move-the-openspec-process-tasks-into-gatehouse-openspec` (design.md) with `split-the-testing-capability`. Verify `git grep split-the-gates-out-of-the-testing-capability` finds nothing, and `mix gatehouse.openspec.status` states every change. Oracle: a name left in one file is found by the grep.
  {no-behavior: removing a draft and renaming it in two others; no logic}

## 5. Gates

- [ ] 5.1 Run `openspec validate bring-the-other-specs-under-their-bytes-ceilings --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`.
  {no-behavior: gate runs; no logic}
