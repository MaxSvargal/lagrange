## 1. Remote claim

- [x] 1.1 Prove the claim first: in a scratch bare repository, pushing a blob to `refs/ids/verification/FR-011` succeeds once and a second claimant's blob is rejected without force. Write `verification/FR-1158/S1` to `S4` in `packages/gatehouse_openspec/test/gatehouse/open_spec/id_remote_test.exs` over a bare remote and two clones; all red on `main`. Then add the claim, listing and ref deletion to `Gatehouse.OpenSpec.IdReservations` and `IdNext` by design D1 to D3. Verify S1 to S4 and `id_reservation_test.exs`. Oracle: a claim that pushes a shared commit sha instead of a per-claimant blob fails S2.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex -- `claim/4` pushed with a leading `+` (force)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/id_remote_test.exs -- "a claim made after the listing is rejected and the caller takes the next number"
- [x] 1.2 Add `--claim ID...` to `mix gatehouse.openspec.id_next` by D4 and the `remote:` setting under the OpenSpec settings, defaulting to the remote named `server`. Verify `verification/FR-1158/S5`. Oracle: a claim that overwrites a taken ref fails S5.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/id_next.ex -- `claim_remote/5` answered `:ok` when the push came back `:taken`, and skipped the listed-claims branch
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/id_remote_test.exs -- "a hand-picked id is claimed, and a taken one names its holder"

## 2. The check

- [x] 2.1 Write `verification/FR-1160/S1` to `S5` in `packages/gatehouse_openspec/test/gatehouse/open_spec/unreserved_ids_test.exs`; all red on `main`. Add `Gatehouse.OpenSpec.UnreservedIds` by D5 and its `precommit` step in `ops/lib/gates.ex`. Verify S1 to S5 and `mix gatehouse.brief --gates` lists the step. Oracle: a check that ignores the base ref fails S4; one that ignores the remote fails S3.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/unreserved_ids.ex -- `findings/1` dropped the base-declared filter, and separately `check/3` read no remote claims
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/unreserved_ids_test.exs -- "an id the base already declares is not reported" and "an id another branch claimed names the holder and the next free id"

## 3. The prompts

- [x] 3.1 The "Requirement ids" section of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md` exists; add its `--claim ID` line once task 1.2 ships, by D6. Write `verification/FR-1159/S1` to `S3` in `lane_protocol_ids_test.exs` and `coder_prompt_test.exs`. Verify S1 to S3 and `skills_install_test.exs`. Oracle: the section removed fails S1 and S2.
  {no-behavior: prompt text}

## 4. Documents and gates

- [x] 4.1 Add the lines on the remote claim and the check to `docs/agents/gates.md` beside the FR-1105 line, each with a `(check: ...)` pointer; update the `id_next` and `IdReservations` moduledocs. Verify `mix docs.rules`.
  {no-behavior: documentation}
- [x] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate claim-requirement-ids-on-the-shared-remote --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
