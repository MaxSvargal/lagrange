## 1. Plan

- [ ] 1.1 Put the six capability names and their requirement lists of the proposal to the owner as one SCR (`openspec/templates/scr.md`), with the sizes re-measured on the `main` of that day (the proposal holds those of 2026-11-14, when only `testing` was over the cap) and the question whether to split now, split `platform` only, or not split. Verify the SCR records the decision and date. Switch this change to the `lagrange` schema once it is answered, with the deltas of task 2.1. {tokens: 30000} {tier: standard}
  {no-behavior: planning only}

## 2. The move

- [ ] 2.1 After `split-the-testing-capability` task 1.1 lands the move script and `keep-only-shared-utilities-in-the-web-kit` has archived (design D5), run `elixir ops/scripts/move_requirements.exs FROM TO ID...` once per row of the proposal's table and commit the deltas it writes. Verify each run's `--check` exits 0 and the sizes it prints equal the table's, or the table is corrected to them. Oracle: one changed word in a moved block makes `--check` exit non-zero and name the block. {tokens: 100000}
- [ ] 2.2 In a scratch worktree run `openspec archive bring-the-other-specs-under-their-bytes-ceilings --yes`, then `mix gatehouse.openspec.lock --write` and compare the sorted id and digest pairs of `openspec/specs/obligations.lock` with those on the base. Verify the two sets are equal and `mix gatehouse.openspec.bytes` reports no spec over the cap. Oracle: a block re-wrapped by the script changes its digest, so the sets differ by that id. {tokens: 50000}
- [ ] 2.3 For each open change that ADDs or MODIFIES a moved id, move the block to its own `specs/<capability>/spec.md` in a commit of that change. Verify `mix gatehouse.openspec.ids` reports no collision and no misfiled id. Oracle: a block left in `specs/<source>/` is reported as misfiled. {tokens: 120000}

## 3. The rule and the Purposes

- [ ] 3.1 Add one sentence to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`, beside the sentence `split-the-testing-capability` task 2.2 adds: a requirement of a moved subject goes under `specs/<capability>/` with an id from `mix gatehouse.openspec.id_next <capability>`. Verify `mix gatehouse.doc_rules` reports no new finding. {tokens: 15000} {tier: standard}
  {no-behavior: one sentence of a skill reference; no logic}
- [ ] 3.2 In the archive commit, write each new capability's Purpose and run `mix gatehouse.openspec.lock --write`. Verify `mix gatehouse.openspec.bytes` reports no spec over the cap and `mix gatehouse.openspec.lock --write` changes no digest. Oracle: a capability without a Purpose is reported by `openspec validate --strict`. {tokens: 30000}

## 4. Gates

- [ ] 4.1 Run `openspec validate bring-the-other-specs-under-their-bytes-ceilings --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`. {tokens: 20000} {tier: standard}
  {no-behavior: gate runs; no logic}
