## MODIFIED Requirements

### Requirement: `verification/FR-1213` - a person narrows an approved contract by an accepted SCR

`mix gatehouse.openspec.approve CHANGE... --narrow` SHALL approve a proposed
contract that `verification/FR-1212` finds narrower only when the run is a
person's (`--by person`, `GATEHOUSE_ACTOR` unset) and the change's own
`scr/` holds an accepted SCR
(`Gatehouse.OpenSpec.Scr.accepted?/1`) whose `Covers:` lines name every
narrowed element: `contract.yaml#<scenario id>`, `contract.yaml#<key>` or
`contract/<path>`. A `contract/` file such an SCR covers and the proposed
directory lacks SHALL be removed in the same commit. It SHALL refuse
`--narrow` with `--by orchestrator` unless the setting below allows it, and
for an `agent` or `runner` actor, with `approve.narrow_actor`, and a
narrowing an accepted SCR does not cover with `approve.narrow_scr`, naming
each uncovered element. Every other rule of the approval SHALL hold. The
commit SHALL carry `Approval-Kind: narrowing` and `Amends: <change>`.

Of several changes in one call each SHALL be judged alone by these rules.
One refused SHALL refuse the call, the others with
`approve.narrow_together` naming it, and no contract SHALL be written; else
all SHALL be one commit with an `Amends:` line each.

Where the product sets `openspec: [orchestrator_narrows: [except: NAMES]]`,
`--by orchestrator` SHALL be allowed for a main session under the same
rules, and its commit SHALL also carry `Approved-By: orchestrator`. It
SHALL still be refused with `approve.narrow_actor`, naming each reason,
when the change is one an orchestrator may not approve at all (its
`blast_radius:` or `autonomy:`, a guard of `openspec/guards.txt`), when the
change or its contracts touch a capability of `deep_capabilities:` or a
capability or app of `except:`, when a covering SCR states the blast radius
`critical`, or when that SCR or a narrowed element names a field of
`tenant_fields:`. What cannot be told SHALL be the person's: a change that
names no capability or states no `blast_radius:`, a contract that cannot be
read, and a covering SCR that states no one blast radius. The setting SHALL
be absent by default. `--check` SHALL answer for any actor as the run by
that `--by` would.

#### Scenario: a covered narrowing {#verification/FR-1213/S1}
- **GIVEN** an in-progress change whose approved contract lists two scenarios with a test file each, a proposed contract that drops one scenario and its file, and an SCR with `Decision: accepted` covering both
- **WHEN** a person runs `mix gatehouse.openspec.approve CHANGE --narrow --reapprove --commit`
- **THEN** `contract.yaml` lacks the scenario, the test file is gone, and the commit carries `Approval-Kind: narrowing` and `Amends: CHANGE`

#### Scenario: not a person {#verification/FR-1213/S2}
- **GIVEN** the tree of S1
- **WHEN** the command runs with `--by orchestrator`, or with `GATEHOUSE_ACTOR=agent`
- **THEN** it is refused with `approve.narrow_actor` and nothing is written

#### Scenario: an uncovered narrowing {#verification/FR-1213/S3}
- **GIVEN** the tree of S1 with the SCR's `Decision:` line removed, and again with its `Covers:` naming only the scenario
- **WHEN** a person runs the command of S1
- **THEN** each is refused with `approve.narrow_scr`, the second naming only the test file, and nothing is written

#### Scenario: the orchestrator signs where the product lets it {#verification/FR-1213/S4}
- **GIVEN** a contained change whose proposed contract drops a scenario that an accepted, contained SCR covers, and `orchestrator_narrows: [except: []]`
- **WHEN** a main session runs the command of S1 with `--by orchestrator`
- **THEN** the commit carries `Approval-Kind: narrowing`, `Amends: CHANGE` and `Approved-By: orchestrator`, and `readonly` passes it for an agent; an `agent` or `runner` actor is refused with `approve.narrow_actor`

#### Scenario: what the person kept {#verification/FR-1213/S5}
- **GIVEN** the tree of S4 with, one at a time, its capability in `deep_capabilities:` or `except:`, its app in `except:`, `blast_radius: critical` or none, `autonomy: human`, a touched guard, an SCR that is critical or states no radius, and an SCR that names `tenant_id`
- **WHEN** the orchestrator runs the command
- **THEN** each is refused with `approve.narrow_actor` naming that reason, nothing is written, and a person's run approves it

#### Scenario: a rehearsal answers for the signer {#verification/FR-1213/S6}
- **GIVEN** the tree of S4 without the setting, with it, and with the app in `except:`
- **WHEN** an agent runs the command with `--by orchestrator --check`
- **THEN** it answers as the run of a main session by the orchestrator does, and writes nothing

#### Scenario: several narrowings in one call {#verification/FR-1213/S7}
- **GIVEN** two changes like the one of S4
- **WHEN** a person names both in the command of S1, and again the orchestrator where the product lets it
- **THEN** one commit holds both contracts and an `Amends:` line for each, and `readonly` passes it for an agent

#### Scenario: one refused refuses the call {#verification/FR-1213/S8}
- **GIVEN** the two changes of S7, the second with an SCR that is not accepted, and again with `blast_radius: critical` under `--by orchestrator`
- **WHEN** both are named with `--commit`, without it, and with `--check`
- **THEN** the second is refused with its own reason, the first with `approve.narrow_together`, and neither the tree nor HEAD changes

### Requirement: `verification/FR-9156` - the readonly step passes what an approval wrote

The `readonly` step SHALL pass, for every actor, a read-only path under the directory `<changes>/C/` of an open change `C` (never under `<changes>/archive/`) when the working tree holds it as HEAD does and every commit between the fork and HEAD that changes it leaves there exactly the content, or the absence, that `Gatehouse.OpenSpec.Approve` writes there when it approves, with `reapprove: true`, the open changes whose directories that commit touches, run over a copy of that commit's parent tree. The replay SHALL be without `narrow:`, except for a commit that carries `Approval-Kind: narrowing` and `Approved-By: person` or `orchestrator`: it SHALL be replayed with `narrow: true` by that signer, under every rule of `verification/FR-1213`, the SCRs and settings being the parent tree's. The step SHALL judge by that content alone, never by the commit's author or an environment switch, and a trailer SHALL choose the replay and pass nothing by itself, so a person's and an orchestrator's approval pass alike. Every other change to a read-only path SHALL stay a finding, and a path whose replay fails or cannot be judged SHALL stay a finding.

#### Scenario: a genuine approval commit passes {#verification/FR-9156/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/.openspec.yaml` and `openspec/changes/*/contract.yaml`, and a base holding the draft change `c` with `proposed/contract.yaml`
- **WHEN** the branch holds the commit `mix gatehouse.openspec.approve c --commit` wrote, by a person `persons:` does not list, and an agent runs the `readonly` step
- **THEN** it passes

#### Scenario: an approval commit with an extra contract edit blocks {#verification/FR-9156/S2}
- **GIVEN** the base of S1
- **WHEN** the approval commit also changes a line of `openspec/changes/c/contract.yaml` that the approval did not write
- **THEN** the step blocks naming `openspec/changes/c/contract.yaml` and not `.openspec.yaml`

#### Scenario: an approval commit touching an archived change blocks {#verification/FR-9156/S3}
- **GIVEN** the base of S1 and `readonly:` also holding `openspec/changes/archive/**`, the base holding the archived change `2026-12-01-old`
- **WHEN** the approval commit also changes a file of `openspec/changes/archive/2026-12-01-old/`
- **THEN** the step blocks naming that file

#### Scenario: an orchestrator's approval passes {#verification/FR-9156/S4}
- **GIVEN** the base of S1
- **WHEN** the branch holds the commit `mix gatehouse.openspec.approve c --by orchestrator --commit` wrote, trailer `Approved-By: orchestrator`
- **THEN** the step passes

#### Scenario: a person's narrowing passes {#verification/FR-9156/S5}
- **GIVEN** the commit a person's `--narrow --commit` wrote over a covered narrowing, and that commit with one more line in the contract
- **WHEN** an agent runs the `readonly` step on each
- **THEN** the first passes, and the second blocks naming the contract

### Requirement: `verification/FR-9170` - the readonly step passes a staged approval

The `readonly` step SHALL pass a read-only path of an open change that is staged and not committed when `Gatehouse.OpenSpec.Approve`, replayed over a copy of HEAD for every open change the index touches, writes exactly the staged content, and the actor is one that may approve. The approval SHALL name the signer of a narrowing to the hooks of its own commit in `GATEHOUSE_NARROWED_BY`, unset for any other approval, and the replay SHALL then be that signer's narrowing; an `agent` or a `runner` SHALL pass nothing by it. One path outside those changes, or one path whose content differs, SHALL leave every read-only path of that index a finding.

#### Scenario: two approvals staged together pass {#verification/FR-9170/S1}
- **GIVEN** two open changes whose proposals are in HEAD, both approved by `Gatehouse.OpenSpec.Approve` and staged
- **WHEN** the step runs for a person
- **THEN** it holds no finding

#### Scenario: one changed byte refuses both {#verification/FR-9170/S2}
- **GIVEN** the same index with one more line in the second contract, and another with a file of `lib/` beside the approvals
- **WHEN** the step runs for a person
- **THEN** each names both contracts

#### Scenario: an agent's index stays refused {#verification/FR-9170/S3}
- **GIVEN** the index of S1
- **WHEN** the step runs for an `agent` and for a `runner`
- **THEN** each names both contracts

#### Scenario: a staged narrowing passes for its signer {#verification/FR-9170/S4}
- **GIVEN** a covered narrowing by a person, and one by the orchestrator where the product lets it, each staged
- **WHEN** the step runs inside the approval's commit, without the signer named, and with the signer named for an `agent` and a `runner`
- **THEN** it passes the first and names the contract in the others

#### Scenario: a staged narrowing with an edit stays refused {#verification/FR-9170/S5}
- **GIVEN** a person's staged narrowing with one more line in the contract, and one staged as the orchestrator's in a product that does not let it
- **WHEN** the step runs for a person
- **THEN** each names the contract
