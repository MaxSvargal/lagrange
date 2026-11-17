## 1. Plan

- [ ] 1.1 At the start of the apply, re-measure `wc -c` of `coding-loop` and `verification` on the `main` of the day and rescan `openspec/changes/*/specs/**` for the ids the groups move that an open change MODIFIES or REMOVES. Correct the proposal's tables to the result: a new hit leaves the id in the source and joins the waiting table. Remove `skip_specs: true` from this change's `.openspec.yaml`. Verify the proposal's byte tables equal the re-measured numbers (or are corrected to them) and the waiting table lists every hit of the scan. Oracle: a draft that modifies a moved id and is not in the table is named by the scan. {tokens: 25000}
  {no-behavior: planning only}

## 2. Prove the move

- [ ] 2.1 Generalise `ops/scripts/check_split.exs CHANGE`: read the source spec of each REMOVED entry from its id namespace (`coding-loop/FR-NNN` reads `openspec/specs/coding-loop/spec.md`), and take the ids that must not move from an optional `--keep ID...` list instead of the 26 ids of `split-the-testing-capability`. Verify the script still exits 0 on the deltas of the archived `split-the-testing-spec-by-subject`, read against the base where those specs were living (`git show 266418863:openspec/specs/testing/spec.md`). Oracle: one changed word in an ADDED block makes it exit non-zero and name the id. {tokens: 40000}
- [ ] 2.2 Add `ops/scripts/split_specs.exs CHANGE FROM TO ID...` that copies each named block of `openspec/specs/FROM/spec.md` byte for byte into `specs/TO/spec.md` of the change (ADDED) and writes its REMOVED entry (Reason names `TO`, Migration says the id stays valid) into `specs/FROM/spec.md`, and exits non-zero for an id the living spec does not hold or one already moved. Verify, for one group, that `elixir ops/scripts/check_split.exs CHANGE` exits 0 on its output. Oracle: an id absent from the living spec makes the script exit non-zero and name it. {tokens: 40000}
- [ ] 2.3 Write the thirteen deltas by running the script once per row of the proposal's first table (`specs/coding-loop/`, `specs/verification/` and the eleven new capabilities), leaving out the waiting ids. Verify `elixir ops/scripts/check_split.exs split-the-coding-loop-and-verification-specs --keep <the waiting ids>` exits 0 and reports 154 blocks moved (the sum of the table's requirement counts, adjusted by task 1.1). Oracle: a block whose trailing blank line is trimmed is reported as a byte difference. {tokens: 40000}

## 3. Archive in a scratch worktree

- [ ] 3.1 In a scratch worktree run `openspec archive split-the-coding-loop-and-verification-specs --yes`, write each new spec's Purpose, then `mix gatehouse.openspec.lock --write`. Verify the sorted id-and-digest pairs of `openspec/specs/obligations.lock` and the sorted requirement ids of `openspec/specs/**/spec.md` equal the base's, and `mix gatehouse.openspec.bytes` reports no spec over the cap, with `coding-loop` below 70000 and `verification` below 100000. Oracle: a block the archive re-wraps changes its digest, so the sets differ by that id. {tokens: 40000}
- [ ] 3.2 Prove no citation dangles: the files under `packages`, `ops`, `docs` and `.gatehouse.exs` that name a moved id are the same list on the base and in the scratch worktree, and `mix gatehouse.openspec.ids` reports no collision, no misfiled id and no dangling citation. Oracle: removing one ADDED block makes the source-citation step name each file that cites its id. {tokens: 30000}

## 4. Writers

- [ ] 4.1 Add one sentence to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`, beside the one `split-the-testing-spec-by-subject` added: a requirement goes under the capability of its subject, listed with its subject in one line each for the eleven capabilities of this change, with an id from `mix gatehouse.openspec.id_next` for that capability. Verify `mix gatehouse.doc_rules` reports no new finding. {tokens: 10000}
  {no-behavior: one sentence of a skill reference; no logic}

## 5. Gates

- [ ] 5.1 Run `openspec validate split-the-coding-loop-and-verification-specs --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `mix precommit`. Verify each exits 0 and `mix gatehouse.openspec.check` has no `SpecBytes` finding for `coding-loop` or `verification`. {tokens: 15000}
  {no-behavior: gate runs; no logic}
- [ ] 5.2 For each waiting id of the proposal, once its open change archives, move it to its capability in a one-id follow-up with the same script. Verify `check_split.exs` exits 0 for the follow-up and the waiting table is empty. {tokens: 20000}
  {no-behavior: follow-up moves with the proven script; no logic}
