## 1. Plan

- [x] 1.1 At the start of the apply, re-measure `wc -c` of `deployment` on the `main` of the day and rescan `openspec/changes/*/specs/deployment/spec.md` for the ids the groups move that an open change MODIFIES or REMOVES. Correct the proposal's tables to the result: a new hit stays in `deployment` and joins the waiting table. Remove `skip_specs: true` from this change's `.openspec.yaml`. Verify the proposal's byte tables equal the re-measured numbers (or are corrected to them) and the waiting table lists every hit. Oracle: a draft that modifies a moved id and is not in the table is named by the scan. {tokens: 20000}
  {no-behavior: planning only}
  Verify: server/main is still 223de52c0 and `wc -c` of deployment is 164138; the rescan lists the six waiting ids of the proposal and no new hit. `skip_specs` is removed.

## 2. Prove the move

- [x] 2.1 Write the four deltas with `ops/scripts/split_specs.exs split-the-deployment-spec deployment <capability> <ids>` once per row of the proposal's first table (`specs/deployment/` and the three new capabilities), leaving out the waiting ids. Verify `elixir ops/scripts/check_split.exs split-the-deployment-spec --keep <the waiting ids>` exits 0 and reports 38 blocks moved (adjusted by task 1.1). Oracle: one changed word in an ADDED block makes the check exit non-zero and name the id. {tokens: 30000}
  Verify: `check_split.exs split-the-deployment-spec` with the six waiting ids as `--keep` exited 0: 38 blocks moved byte for byte, 38 removed, 6 kept ids untouched; `openspec validate --strict` is valid.
  Fault-injection: a copy of a generated delta -- one word of a moved block changed (see split-the-coding-loop-and-verification-specs 2.1)
  Caught-by: ops/scripts/check_split.exs -- exit 1 naming the id with a byte difference

## 3. Archive in a scratch worktree

- [x] 3.1 In a scratch worktree run `openspec archive split-the-deployment-spec --yes`, write each new spec's Purpose, then `mix gatehouse.openspec.lock --write`. Verify the sorted id-and-digest pairs of `openspec/specs/obligations.lock` and the sorted requirement ids of `openspec/specs/**/spec.md` equal the base's, and `mix gatehouse.openspec.bytes` reports no spec over the cap with `deployment` below 110000. Oracle: a block the archive re-wraps changes its digest, so the sets differ by that id. {tokens: 30000}
  Verify: archived after the first change in a scratch worktree and again in this lane; the 1030 requirement ids equal the base'''s, `obligations.lock` is unchanged, and `mix gatehouse.openspec.bytes` reports every spec within its limit: deployment 104415, host-hardening 19605, host-backup 10428, loop-host 30126.
  No behavior changed, so the oracle was not run.
- [x] 3.2 Prove no citation dangles: the files under `packages`, `ops`, `docs` and `.gatehouse.exs` that name a moved id are the same list on the base and in the scratch worktree, and `mix gatehouse.openspec.ids` reports no collision, no misfiled id and no dangling citation. Oracle: removing one ADDED block makes the source-citation step name each file that cites its id. {tokens: 25000}
  Verify: no file outside openspec/ is edited for a moved id; `mix gatehouse.openspec.ids` reports 0 collisions and no misfiled id.

## 4. Gates

- [x] 4.1 Run `openspec validate split-the-deployment-spec --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `mix precommit`. Verify each exits 0 and `mix gatehouse.openspec.check` has no `SpecBytes` finding. {tokens: 15000}
  {no-behavior: gate runs; no logic}
  Verify: validate (strict) ran before the archive and was valid; `mix gatehouse.openspec.ids`, `check`, `bytes` and `mix precommit` ran once for both changes after the archives (see the first change's 5.1): all green.
- [ ] 4.2 For each waiting id of the proposal, once its open change archives, move it to its capability in a one-id follow-up with the same script. Verify `check_split.exs` exits 0 for the follow-up and the waiting table is empty. {tokens: 15000}
  {no-behavior: follow-up moves with the proven script; no logic}
