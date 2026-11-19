## ADDED Requirements

### Requirement: `verification/FR-1060` - every name a Lagrange skill uses exists

The check of `coding-loop/FR-121` SHALL run over every skill directory
under the plugin's `priv/claude_plugin/skills/` whose name starts with
`lagrange-`, and SHALL also fail, naming the name and the file, for
each skill name of the form `lagrange-NAME` or `openspec-NAME` that no
skill directory of the plugin holds, and for each `references/NAME.md`
that does not exist beside the skill that names it. A mix task and a
loop tool SHALL exist as `coding-loop/FR-121` says.

#### Scenario: a missing reference {#verification/FR-1060/S1}
- **GIVEN** a copy of `lagrange-reviewer/SKILL.md` naming `references/merge.md`, which does not exist
- **WHEN** the check runs
- **THEN** it fails naming `references/merge.md` and the skill

#### Scenario: a mistyped mix task {#verification/FR-1060/S2}
- **GIVEN** a copy of `lagrange-lane-protocol` naming `mix gatehouse.openspec.task_comit`
- **WHEN** the check runs
- **THEN** it fails naming `gatehouse.openspec.task_comit` and the file

#### Scenario: the shipped skills {#verification/FR-1060/S3}
- **WHEN** the check runs over the plugin as shipped
- **THEN** it passes for `lagrange-orchestrator`, `lagrange-reviewer` and `lagrange-lane-protocol`

### Requirement: `verification/FR-1061` - every Lagrange skill ships graded prompts

Each `lagrange-*` skill of the plugin SHALL hold `evals/evals.json`
with at least three prompts, each with a `prompt`, an
`expected_output` and at least one entry in `expectations`. The plugin
test SHALL fail, naming the skill and the prompt, on a missing file, a
prompt without expectations, or fewer than three prompts. On the live
tier, each prompt SHALL run three times in a session that loads the
plugin, a grader session SHALL judge each expectation against the
session's output and tool calls, and the suite SHALL fail when any
expectation holds in fewer than two runs of three, writing each
skill's pass rates to `_build/skill_evals/SKILL.json`.

#### Scenario: a skill with no evals {#verification/FR-1061/S1}
- **GIVEN** a `lagrange-*` skill directory without `evals/evals.json`
- **WHEN** the plugin test runs
- **THEN** it fails naming the skill

#### Scenario: a prompt without expectations {#verification/FR-1061/S2}
- **GIVEN** an `evals.json` whose second prompt has an empty `expectations` list
- **WHEN** the plugin test runs
- **THEN** it fails naming the skill and that prompt's id

#### Scenario: an eval that can fail {#verification/FR-1061/S3}
- **GIVEN** a copy of `lagrange-reviewer` without its route table
- **WHEN** the live eval suite runs its escalation prompt
- **THEN** the expectation that the person gets one question with a recommendation holds in fewer than two runs of three, and the suite fails naming it

### Requirement: `verification/FR-1334` - the rule sections of a Lagrange skill are generated from the rules registry

Each shipped `lagrange-*` skill that states rules SHALL hold them in one
block between the lines `<!-- rules: generated -->` and
`<!-- rules: end -->`, written by the generator of the rules registry
for that skill's actor and role. The plugin test SHALL fail, naming the
skill and the first differing line, when the block differs from the
generator's output for the shipped registry. A rule line outside the
block that the generator also writes SHALL fail the same test as a
duplicate.

#### Scenario: a hand edit inside the block fails {#verification/FR-1334/S1}
- **GIVEN** a copy of `lagrange-lane-protocol` whose generated block has one rule line reworded by hand
- **WHEN** the plugin test runs over the copy
- **THEN** it fails naming `lagrange-lane-protocol` and the reworded line

#### Scenario: the shipped skills match the registry {#verification/FR-1334/S2}
- **GIVEN** the shipped `lagrange-lane-protocol`, `lagrange-reviewer` and `lagrange-orchestrator`
- **WHEN** the plugin test runs
- **THEN** each block equals the generator's output and no generated rule line appears outside it

#### Scenario: a duplicated rule outside the block fails {#verification/FR-1334/S3}
- **GIVEN** a copy of `lagrange-lane-protocol` that repeats the generated `--no-verify` rule line under `## Git`
- **WHEN** the plugin test runs over the copy
- **THEN** it fails naming the skill and the duplicated line
