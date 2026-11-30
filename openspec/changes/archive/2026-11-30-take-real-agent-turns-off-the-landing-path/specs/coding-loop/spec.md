## ADDED Requirements

### Requirement: `coding-loop/FR-1968` - no gate, land, finish, prepush or train starts a real agent turn

No gate step of `precommit` or `prepush`, no `mix lagrange.land` or batch
land, no finish of the loop, no host prepush and no train of the land queue
SHALL start a real agent turn or wait on an agent account. A check that needs
a real agent runs only on a person's request or in a test tier the default
test run excludes.

#### Scenario: the gate lists hold no rehearsal step {#coding-loop/FR-1968/S1}
- **GIVEN** Lagrange's gate lists
- **WHEN** the `precommit` and `prepush` steps are listed
- **THEN** no step name holds `rehearsal`

#### Scenario: a land starts no turn {#coding-loop/FR-1968/S2}
- **GIVEN** a land tree with one open change whose `rehearsal.txt` names another lib tree and one with none
- **WHEN** `mix lagrange.land` lands it
- **THEN** it runs no `mix lagrange.loop rehearse`, commits no rehearsal record, and the records stay as they were

#### Scenario: the host prepush derive starts no turn {#coding-loop/FR-1968/S3}
- **GIVEN** a lane with three stale rehearsal records and a stale baseline row
- **WHEN** the host prepush runs its derive phase and passes
- **THEN** no agent CLI turn ran, the records are unchanged, and the records patch holds the baseline drop alone

### Requirement: `coding-loop/FR-246` - a person rehearses a change to the loop's accounting in one real attended turn

`mix lagrange.loop rehearse CHANGE` SHALL create a scratch repository with a
one-task fixture change, SHALL run `mix lagrange.loop run` on it attended with
the cheapest model of the loop's model table, and SHALL write
`openspec/changes/CHANGE/rehearsal.txt` with the agent CLI version, the model,
the tree hash of `packages/lagrange_loop/lib` it ran on, and the status lines
`mix lagrange.loop status` printed for the run. A person runs it; no gate,
land, finish or train runs it (`coding-loop/FR-1968`). A lane hand-back for a
change that ran it SHALL quote the status lines.

#### Scenario: a rehearsal runs one real turn and records its status lines {#coding-loop/FR-246/S3}
- **GIVEN** a signed-in agent CLI, in the `integration_cli` tier
- **WHEN** a person runs `mix lagrange.loop rehearse c`
- **THEN** the scratch loop converges its one task, and `openspec/changes/c/rehearsal.txt` holds the CLI version, the cheapest model, the tree hash of `packages/lagrange_loop/lib` and a `status` session line with `peak` and `budget`

### Requirement: `coding-loop/FR-351` - one rehearsal turn serves every change a person names on one lib tree

`mix lagrange.loop rehearse` SHALL accept several changes, and `--stale`
for every open change whose `rehearsal.txt` records another
`packages/lagrange_loop/lib` tree, and SHALL run one rehearsal turn for
all of them. When the turn converges it SHALL write the same record
(`coding-loop/FR-246`) into the `rehearsal.txt` of each named change;
when it does not, it SHALL write none and SHALL exit non-zero naming each
change.

#### Scenario: three stale changes, one turn {#coding-loop/FR-351/S1}
- **GIVEN** a checkout with three open changes whose `rehearsal.txt` names an older lib tree and a fake agent that converges
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** the agent is started once and all three records name the current lib tree with outcome `converged`

#### Scenario: a turn that does not converge {#coding-loop/FR-351/S2}
- **GIVEN** the checkout of S1 and a fake agent whose turn fails
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** it exits non-zero naming the three changes and no `rehearsal.txt` changes

## REMOVED Requirements

### Requirement: `coding-loop/FR-246` - a change to the loop's accounting lands after one real attended turn

**Reason**: the `loop.rehearsal` step and the land's rehearsal go (`coding-loop/FR-1968`), and a MODIFIED block cannot drop their scenarios.
**Migration**: re-added under the same id above, the command and its record alone.

### Requirement: `coding-loop/FR-351` - one rehearsal turn serves every change on one lib tree

**Reason**: the land's rehearsal phase goes (`coding-loop/FR-1968`), and a MODIFIED block cannot drop its scenario S3.
**Migration**: re-added under the same id above, without the land sentence and S3.
