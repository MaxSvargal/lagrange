## 1. Plan

- [ ] 1.1 The owner answered both questions on 2026-11-17 (relayed by the orchestrator): the four capability names and groups stand as drafted, and `bring-the-other-specs-under-their-bytes-ceilings` drops its `verification` row through its SCR-001. Once that SCR is accepted, re-measure the sizes on the `main` of the day the deltas are written, rescan the waiting-id table over `openspec/changes/*/specs/**`, correct the proposal's tables to them, and switch this change to the `lagrange` schema. Verify SCR-001 of that change reads `Status: accepted` and the proposal's tables equal the re-measured numbers. {tokens: 20000}
  {no-behavior: planning only}

## 2. Prove the move

- [ ] 2.1 Generalise `ops/scripts/check_split.exs CHANGE`: read the source spec of each REMOVED entry from its id namespace (`coding-loop/FR-NNN` reads `openspec/specs/coding-loop/spec.md`), and take the ids that must not move from an optional `--keep ID...` list instead of the 26 ids of `split-the-testing-capability`. Verify the script still exits 0 on the deltas of the archived `split-the-testing-spec-by-subject`, read against the base where those specs were living (`git show 266418863:openspec/specs/testing/spec.md`). Oracle: one changed word in an ADDED `coding-loop` block makes it exit non-zero and name the id. {tokens: 40000}
- [ ] 2.2 Write the six deltas: ADDED blocks under `specs/staging-deploy/`, `specs/skill-install/`, `specs/landing/` and `specs/spec-process/`, each copied byte for byte from the living spec, and REMOVED entries in `specs/coding-loop/` and `specs/verification/` whose Reason names the new capability and whose Migration says the id stays valid. Leave out the waiting ids of the proposal. Verify `elixir ops/scripts/check_split.exs split-the-coding-loop-and-verification-specs --keep <the waiting ids>` exits 0. Oracle: a block whose trailing blank line is trimmed is reported as a byte difference. {tokens: 80000}

## 3. Archive in a scratch worktree

- [ ] 3.1 In a scratch worktree run `openspec archive split-the-coding-loop-and-verification-specs --yes`, write each new spec's Purpose, then `mix gatehouse.openspec.lock --write`. Verify the sorted id-and-digest pairs of `openspec/specs/obligations.lock` and the sorted requirement ids of `openspec/specs/**/spec.md` equal the base's, and `mix gatehouse.openspec.bytes` reports no spec over the cap. Oracle: a block the archive re-wraps changes its digest, so the sets differ by that id. {tokens: 40000}
- [ ] 3.2 Prove no citation dangles: the files under `packages`, `ops`, `docs` and `.gatehouse.exs` that name a moved id are the same list on the base and in the scratch worktree, and `mix gatehouse.openspec.ids` reports no collision, no misfiled id and no dangling citation. Oracle: removing one ADDED block makes the source-citation step name each file that cites its id. {tokens: 30000}

## 4. Writers

- [ ] 4.1 Add one sentence to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`, beside the one `split-the-testing-spec-by-subject` added: a requirement about the staging deploy goes under `specs/staging-deploy/`, about installing skills under `specs/skill-install/`, about landing lanes under `specs/landing/`, about checks of specs, ids, changes or approvals under `specs/spec-process/`, each with an id from `mix gatehouse.openspec.id_next` for that capability. Verify `mix gatehouse.doc_rules` reports no new finding. {tokens: 10000}
  {no-behavior: one sentence of a skill reference; no logic}

## 5. Gates

- [ ] 5.1 Run `openspec validate split-the-coding-loop-and-verification-specs --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `mix precommit`. Verify each exits 0 and `mix gatehouse.openspec.check` has no `SpecBytes` finding for `coding-loop` or `verification`. {tokens: 15000}
  {no-behavior: gate runs; no logic}
- [ ] 5.2 For each waiting id of the proposal, once its open change archives, move it to its capability in a one-id follow-up with the same script. Verify `check_split.exs` exits 0 for the follow-up and the waiting table is empty. {tokens: 20000}
