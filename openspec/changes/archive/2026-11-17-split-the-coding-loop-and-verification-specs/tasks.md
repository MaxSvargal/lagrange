## 1. Plan

- [x] 1.1 At the start of the apply, re-measure `wc -c` of `coding-loop` and `verification` on the `main` of the day and rescan `openspec/changes/*/specs/**` for the ids the groups move that an open change MODIFIES or REMOVES. Correct the proposal's tables to the result: a new hit leaves the id in the source and joins the waiting table. Remove `skip_specs: true` from this change's `.openspec.yaml`. Verify the proposal's byte tables equal the re-measured numbers (or are corrected to them) and the waiting table lists every hit of the scan. Oracle: a draft that modifies a moved id and is not in the table is named by the scan. {tokens: 25000}
  {no-behavior: planning only}
  Verify: server/main is still 223de52c0, so `wc -c` is 189263, 189193 and 164138 and the rescan lists the same 30 waiting ids as the proposal; no new hit. `skip_specs` is removed.

## 2. Prove the move

- [x] 2.1 Generalise `ops/scripts/check_split.exs CHANGE`: read the source spec of each REMOVED entry from its id namespace (`coding-loop/FR-NNN` reads `openspec/specs/coding-loop/spec.md`), and take the ids that must not move from an optional `--keep ID...` list instead of the 26 ids of `split-the-testing-capability`. Verify the script still exits 0 on the deltas of the archived `split-the-testing-spec-by-subject`, read against the base where those specs were living (`git show 266418863:openspec/specs/testing/spec.md`). Oracle: one changed word in an ADDED block makes it exit non-zero and name the id. {tokens: 40000}
  Verify: `elixir ops/scripts/check_split.exs x --dir <archived change> --specs <266418863 openspec/specs> --keep testing/FR-305` exited 0 (92 blocks moved, 92 removed, 1 kept id). The block reader moved to `ops/scripts/split_blocks.exs`, shared with 2.2.
  Fault-injection: a copy of the generated skill-install delta -- one word of the coding-loop/FR-128 block changed ("skill" to "skil")
  Caught-by: ops/scripts/check_split.exs -- exit 1 with "coding-loop/FR-128 (skill-install): byte difference from the living block"
  Fault-injection: the same delta -- the blank line after the first block deleted
  Caught-by: ops/scripts/check_split.exs -- exit 1 naming coding-loop/FR-128
- [x] 2.2 Add `ops/scripts/split_specs.exs CHANGE FROM TO ID...` that copies each named block of `openspec/specs/FROM/spec.md` byte for byte into `specs/TO/spec.md` of the change (ADDED) and writes its REMOVED entry (Reason names `TO`, Migration says the id stays valid) into `specs/FROM/spec.md`, and exits non-zero for an id the living spec does not hold or one already moved. Verify, for one group, that `elixir ops/scripts/check_split.exs CHANGE` exits 0 on its output. Oracle: an id absent from the living spec makes the script exit non-zero and name it. {tokens: 40000}
  Verify: `split_specs.exs x coding-loop skill-install 128-131 380 383` wrote 6 blocks and `check_split.exs` exited 0 on its output.
  Fault-injection: `split_specs.exs` run with the id 999, which coding-loop does not hold, and again with an id already moved
  Caught-by: ops/scripts/split_specs.exs -- exit 1 with "coding-loop/FR-999: not held by openspec/specs/coding-loop/spec.md" and "coding-loop/FR-128: already moved by this change"
- [x] 2.3 Write the thirteen deltas by running the script once per row of the proposal's first table (`specs/coding-loop/`, `specs/verification/` and the eleven new capabilities), leaving out the waiting ids. Verify `elixir ops/scripts/check_split.exs split-the-coding-loop-and-verification-specs --keep <the waiting ids>` exits 0 and reports 154 blocks moved (the sum of the table's requirement counts, adjusted by task 1.1). Oracle: a block whose trailing blank line is trimmed is reported as a byte difference. {tokens: 40000}
  Verify: `check_split.exs` with the 30 waiting ids as `--keep` exited 0: 154 blocks moved byte for byte, 154 removed, 30 kept ids untouched; `openspec validate --strict` is valid with the thirteen deltas.
  Fault-injection: see 2.1 (the check is the oracle of the generated deltas)
  Caught-by: ops/scripts/check_split.exs -- the trimmed blank line and the changed word of 2.1 were both reported

## 3. Archive in a scratch worktree

- [x] 3.1 In a scratch worktree run `openspec archive split-the-coding-loop-and-verification-specs --yes`, write each new spec's Purpose, then `mix gatehouse.openspec.lock --write`. Verify the sorted id-and-digest pairs of `openspec/specs/obligations.lock` and the sorted requirement ids of `openspec/specs/**/spec.md` equal the base's, and `mix gatehouse.openspec.bytes` reports no spec over the cap, with `coding-loop` below 70000 and `verification` below 100000. Oracle: a block the archive re-wraps changes its digest, so the sets differ by that id. {tokens: 40000}
  Verify: archived in a scratch worktree and again in this lane; the 1030 requirement ids of `openspec/specs/**/spec.md` equal the base'''s (diff empty), `obligations.lock` is unchanged after `mix gatehouse.openspec.lock --write` (every requirement matches its row), and `mix gatehouse.openspec.bytes` reports every spec within its limit: coding-loop 65464, verification 92778, deployment 104415, largest new spec coder-sessions 33554.
  No behavior changed beyond the scripts of 2.1 and 2.2, so the oracle was not run again; the digests of the moved blocks are unchanged.
- [x] 3.2 Prove no citation dangles: the files under `packages`, `ops`, `docs` and `.gatehouse.exs` that name a moved id are the same list on the base and in the scratch worktree, and `mix gatehouse.openspec.ids` reports no collision, no misfiled id and no dangling citation. Oracle: removing one ADDED block makes the source-citation step name each file that cites its id. {tokens: 30000}
  Verify: no file under packages, ops, docs or the gatehouse config is edited for a moved id (the tree diff of the archive touches only openspec/ and the lane'''s own files), `mix gatehouse.openspec.ids` reports 0 collisions with no misfiled id, and `mix gatehouse.openspec.check` reports only the archive index finding, fixed by `archive_index --write`.

## 4. Writers

- [x] 4.1 Add one sentence to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`, beside the one `split-the-testing-spec-by-subject` added: a requirement goes under the capability of its subject, listed with its subject in one line each for the eleven capabilities of this change, with an id from `mix gatehouse.openspec.id_next` for that capability. Verify `mix gatehouse.doc_rules` reports no new finding. {tokens: 10000}
  {no-behavior: one sentence of a skill reference; no logic}
  Verify: the sentence is in lanes.md; the `mix gatehouse.doc_rules` result is recorded in 5.1.

- [ ] 4.2 Catch regrowth early (owner decision of 2026-11-17, relayed by the coordinator): lower `spec_cap:` in `.gatehouse.exs` from 160_000 to 120_000 and its pin in `ops/test/gates/budget_bands_test.exs` ("one spec cap replaces the per-spec rows") to match, so `mix gatehouse.openspec.bytes` warns at 120000. `.gatehouse.exs` is a protected path, so a person applies this edit (a person commit). Verify `mix gatehouse.openspec.bytes` names every spec over 120000 and `mix test` of `ops/test/gates/budget_bands_test.exs` passes; after this change only `platform` (157517 bytes) is over, and `bring-the-other-specs-under-their-bytes-ceilings` moves 16628 of it, which leaves about 140900, so a platform split is the next change. Oracle: a spec grown past 120000 is reported by name. {tokens: 10000}
  {no-behavior: a gate configuration value and the test that pins it}

## 5. Gates

- [x] 5.1 Run `openspec validate split-the-coding-loop-and-verification-specs --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `mix precommit`. Verify each exits 0 and `mix gatehouse.openspec.check` has no `SpecBytes` finding for `coding-loop` or `verification`. {tokens: 15000}
  {no-behavior: gate runs; no logic}
  Verify: after the archive, `openspec validate` ran before it (valid, strict); `mix gatehouse.openspec.ids` 0 collisions; `mix gatehouse.openspec.check` clean; `mix gatehouse.openspec.bytes` every spec within its limit; `mix gatehouse.doc_rules` 34 unenforced (ceiling 34), no new finding; `mix precommit` green on 223de52c0 (the first run failed `format` on the new scripts, fixed with `mix format`).
- [ ] 5.2 For each waiting id of the proposal, once its open change archives, move it to its capability in a one-id follow-up with the same script. Verify `check_split.exs` exits 0 for the follow-up and the waiting table is empty. {tokens: 20000}
  {no-behavior: follow-up moves with the proven script; no logic}
