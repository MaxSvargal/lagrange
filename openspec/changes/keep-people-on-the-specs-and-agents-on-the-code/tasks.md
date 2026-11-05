## 1. Approval

- [x] 1.1 Add `mix gatehouse.openspec.approve CHANGE...` with `--commit`, writing through `Gatehouse.OpenSpec.Metadata`, moving a proposed contract, and refusing an `agent` or `runner` actor; verify `verification/FR-1008/S1` to `S4`; oracle: approving before validating approves S2's bad draft.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- replaced `Validity.change(root, change.id, settings[:validate])` with `:ok` in refusal/5
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs:88 -- "a draft the validator refuses is named with its reason and stays a draft, the rest approved"
- [x] 1.4 Write `verification/FR-1008/S6` first, then add `--by orchestrator` with its refusals (principles, `openspec:` settings, `critical`, a proposed contract naming a resource or app its proposal does not) and the `Approved-By:` and `Approval-Rule:` trailers; verify S6 and that S1 to S4 still pass; oracle: refusing by the contract's resources alone approves S6's critical draft whose contract names nothing new.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex -- replaced `critical(change)` with `[]` in reasons/3, so only the principles, the settings and the contract's resources and apps refuse
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs:268 -- "the orchestrator approves a contained draft and leaves a critical one to the person"
- [x] 1.2 Refuse an agent's diff that sets `approved` in the status check; verify `verification/FR-1009/S1`; oracle: reading the actor from the diff's author instead of `GATEHOUSE_ACTOR` passes S1.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex -- renamed the `:agent` head of approval_findings/3 to `:author_named_agent`, so the actor argument never selects the rule
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/status_agent_test.exs:27 -- "an agent's diff that sets approved fails naming the change; a person or the runner passes"

- [x] 1.3 Write `verification/FR-1033/S1` to `S3` first over fixture changes, then add `Gatehouse.OpenSpec.ProposedContract` to `Gatehouse.OpenSpec.checks/0`, reading the file with the reader `contract.yaml` is read with, and set `proposed_contract: "proposed/contract.yaml"` in Lagrange's `.gatehouse.exs`; verify S1 to S3; oracle: checking ids against `openspec/specs/` instead of the change's deltas passes S1 when another change holds the id, and reading only `- id:` lines with a regex passes S3's entry without `test:`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/proposed_contract.ex -- held the ids of `openspec/specs/` and every open change's deltas instead of the change's own deltas in change_findings/3
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/proposed_contract_test.exs:71 -- "an id the change's deltas do not hold fails naming the change, the file and the id, though another change holds it"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/proposed_contract.ex -- read the scenarios from `- id:` lines with a regex instead of `Gatehouse.OpenSpec.Contract.parse/1`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/proposed_contract_test.exs:107 -- "an entry with no test: fails naming the change and the entry; a draft with no proposed contract passes"

## 2. Autonomy

- [ ] 2.1 Report `autonomy:` in the status check and remove it with `--fix`; run `--fix` on this repository's changes; verify `verification/FR-1010/S1`; oracle: a `--fix` that rewrites the whole file reorders S1's lines.

## 3. Text

- [ ] 3.1 {operator: apply `principle-x.patch` under the amendment procedure} The amendment record and its Sync Impact Report are in `design.md`. The patch is already applied to `principles.md`; the operator ticks this task.
- [ ] 3.3 {operator: apply `principle-x-roles.patch` under the amendment procedure} It brings Principle X's roles paragraph in line with SCR-001; apply it after `principle-x.patch`. The record is the second amendment in `design.md`.
- [ ] 3.2 Update `openspec/config.yaml` (archive belongs to the runner after its finish checks, or a person), `docs/agents/triage-labels.md` (`ready-for-agent` is `status: approved`; `ready-for-human` names an open ask), `docs/agents/conventions.md` (no `autonomy:`), `packages/gatehouse_openspec/priv/openspec/templates/scr.md` ("Behavior change?" says who decides under Principle X) and the other rows of the Sync Impact Report; verify with `rg -n "autonomy|human-authored|human act" openspec/config.yaml docs/agents`.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate keep-people-on-the-specs-and-agents-on-the-code --strict`.
