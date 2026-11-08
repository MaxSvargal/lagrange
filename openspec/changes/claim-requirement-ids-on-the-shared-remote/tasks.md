## 1. Remote claim

- [ ] 1.1 Prove the claim first: in a scratch bare repository, pushing a blob to `refs/ids/verification/FR-011` succeeds once and a second claimant's blob is rejected without force. Write `verification/FR-1158/S1` to `S4` in `packages/gatehouse_openspec/test/gatehouse/open_spec/id_remote_test.exs` over a bare remote and two clones; all red on `main`. Then add the claim, listing and ref deletion to `Gatehouse.OpenSpec.IdReservations` and `IdNext` by design D1 to D3. Verify S1 to S4 and `id_reservation_test.exs`. Oracle: a claim that pushes a shared commit sha instead of a per-claimant blob fails S2.
- [ ] 1.2 Add `--claim ID...` to `mix gatehouse.openspec.id_next` by D4 and the `remote:` setting under the OpenSpec settings, defaulting to the remote named `server`. Verify `verification/FR-1158/S5`. Oracle: a claim that overwrites a taken ref fails S5.

## 2. The check

- [ ] 2.1 Write `verification/FR-1160/S1` to `S5` in `packages/gatehouse_openspec/test/gatehouse/open_spec/unreserved_ids_test.exs`; all red on `main`. Add `Gatehouse.OpenSpec.UnreservedIds` by D5 and its `precommit` step in `ops/lib/gates.ex`. Verify S1 to S5 and `mix gatehouse.brief --gates` lists the step. Oracle: a check that ignores the base ref fails S4; one that ignores the remote fails S3.

## 3. The prompts

- [ ] 3.1 The "Requirement ids" section of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md` exists; add its `--claim ID` line once task 1.2 ships, by D6. Write `verification/FR-1159/S1` to `S3` in `lane_protocol_ids_test.exs` and `coder_prompt_test.exs`. Verify S1 to S3 and `skills_install_test.exs`. Oracle: the section removed fails S1 and S2.
  {no-behavior: prompt text}

## 4. Documents and gates

- [ ] 4.1 Add the lines on the remote claim and the check to `docs/agents/gates.md` beside the FR-1105 line, each with a `(check: ...)` pointer; update the `id_next` and `IdReservations` moduledocs. Verify `mix docs.rules`.
  {no-behavior: documentation}
- [ ] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate claim-requirement-ids-on-the-shared-remote --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
