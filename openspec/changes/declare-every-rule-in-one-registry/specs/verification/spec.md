## ADDED Requirements

### Requirement: `verification/FR-1322` - a rule is declared once, in one registry

The registry SHALL hold every rule of a repository as one entry with an
id, a statement, a subject, an actor scope (`agent`, `runner`,
`orchestrator`, `person`), a role scope (`lane`, `turn`, or both), its
enforcement points, a failure policy (`closed` or `open`), a fix text and
an optional path scope. Entries SHALL come from each module the
repository's `extensions:` lists that declares rules, and from the
`rules:` section of `.gatehouse.exs`. Loading the registry SHALL fail
naming the entry when two entries share an id, when an entry lacks a
field, or when an entry of class `security` declares the failure policy
`open`.

#### Scenario: an extension contributes its rules {#verification/FR-1322/S1}
- **GIVEN** a fixture project whose `extensions:` lists a module declaring the rule `lane.one_commit`, and a `rules:` section declaring `product.no_vendor_skills`
- **WHEN** `mix gatehouse.rules` runs
- **THEN** it lists both ids with their statements, scopes and points, and the platform rules of `gatehouse`

#### Scenario: a duplicate id fails {#verification/FR-1322/S2}
- **GIVEN** the fixture of S1 plus a `rules:` entry with the id `lane.one_commit`
- **WHEN** `mix gatehouse.rules` runs
- **THEN** it exits non-zero naming `lane.one_commit` and both places that declare it

#### Scenario: a security rule cannot fail open {#verification/FR-1322/S3}
- **GIVEN** a `rules:` entry of class `security` with `failure: :open`
- **WHEN** the registry loads
- **THEN** it fails naming the entry and the field `failure`

### Requirement: `verification/FR-1323` - an enforcement point names a configured mechanism

Each enforcement point SHALL name one kind (`check`, `guard`,
`preflight`, `openspec`) and one id. `mix gatehouse.openspec.check` SHALL
fail naming the rule and the point when the id resolves to no gate step
or check of the repository, no guard its hook configuration registers,
no loop preflight check, or no check of `Gatehouse.OpenSpec.checks/0`,
and when a setting the point declares it needs is empty. A rule with no
point SHALL count as unenforced, and the count SHALL be the
`(unenforced)` tags of the docs plus the registry's rules with no point,
reported against `docs/agents/unenforced-rules.ceiling` as
`verification/FR-048` reports it. A `(check: <ref>)` tag SHALL resolve
when `<ref>` is a rule id, as it does for a step name or a tracked path.

#### Scenario: a point on an empty setting fails {#verification/FR-1323/S1}
- **GIVEN** a rule whose point is `check: readonly` needing the setting `readonly:`, in a fixture project with no `readonly:` key
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails naming the rule id, the point `check: readonly` and the empty setting `readonly:`

#### Scenario: a point on an unknown guard fails {#verification/FR-1323/S2}
- **GIVEN** a rule whose point is `guard: no_force_push` and a hook configuration that registers no such guard
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails naming the rule id and `guard: no_force_push`

#### Scenario: a rule without a point is counted {#verification/FR-1323/S3}
- **GIVEN** a ceiling of 2, one `(unenforced)` tag in `CLAUDE.md` and two registry rules with no point
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it passes and prints a note naming the ceiling file and the count 3

#### Scenario: a tag cites a rule id {#verification/FR-1323/S4}
- **GIVEN** a `CLAUDE.md` paragraph ending `(check: git.one_c)` and a registry rule `git.one_c` with a configured point
- **WHEN** `mix gatehouse.doc_rules` runs
- **THEN** the paragraph is cited and no dangling reference is reported

#### Scenario: a loop preflight point resolves {#verification/FR-1323/S5}
- **GIVEN** a project whose `extensions:` lists `Lagrange.Loop.Config`, one rule with the point `preflight: forbidden_env` and one with `preflight: no_such_check`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports no finding for the first rule and fails naming the second rule and `preflight: no_such_check`

### Requirement: `verification/FR-1324` - the prose an agent reads is generated from the registry

`mix gatehouse.rules --write` SHALL write, between `rules:start` and
`rules:end` markers, the rules index of `CLAUDE.md`, the rule section of
each shipped skill whose role the rule's scope names, and the rules
region of `openspec/config.yaml` `context:`, each from the registry
alone. The gate SHALL fail naming the file and `mix gatehouse.rules
--write` when a generated region differs from what the registry renders
now. Every refusal that a guard, a gate step or a preflight check makes
for a rule SHALL print the rule's id and its fix text from the registry.

#### Scenario: a hand edit in a region fails {#verification/FR-1324/S1}
- **GIVEN** a fixture project with a generated `CLAUDE.md` region, and one line inside it changed by hand
- **WHEN** the gate runs the rules region check
- **THEN** it fails naming `CLAUDE.md` and `mix gatehouse.rules --write`

#### Scenario: a skill gets the rules of its role {#verification/FR-1324/S2}
- **GIVEN** a rule scoped to role `lane` and a rule scoped to role `turn` only
- **WHEN** `mix gatehouse.rules --write` runs
- **THEN** the lane skill's region holds the first statement and not the second, and the text outside the region is unchanged

#### Scenario: a refusal carries the fix {#verification/FR-1324/S3}
- **GIVEN** a rule `git.one_c` whose fix is `Name the checkout once: git -C <absolute path> ...` and a guard enforcing it
- **WHEN** the guard refuses a command
- **THEN** the refusal text begins with `git.one_c` and holds the fix text exactly

### Requirement: `verification/FR-1325` - an agent lists the rules that apply where it works

`mix gatehouse.rules` SHALL print every rule of the registry with its
statement, scope, points and fix; `--actor A` and `--role R` SHALL keep
the rules whose actor and role scopes hold A and R; `--path P` SHALL keep the rules whose path scope
matches P, including the paths a rule's scope takes from a setting such
as `readonly:`; `--short` SHALL print one line per rule within 4096
bytes. `--env` SHALL print the rows of the environment table of
`gates/FR-037` that a rule of the registry names, and nothing it does not
read from that table. The plugin's `SessionStart` hook SHALL add the
output of `mix gatehouse.rules --actor <actor> --short` to the session's
context, with `<actor>` the actor the session is bound to and `agent`
when none is bound.

#### Scenario: rules for an agent {#verification/FR-1325/S1}
- **GIVEN** a rule scoped to `agent` and a rule scoped to `person` only
- **WHEN** `mix gatehouse.rules --actor agent` runs
- **THEN** it prints the first and not the second

#### Scenario: may I write this path {#verification/FR-1325/S2}
- **GIVEN** `readonly: ["openspec/specs/**"]` and the read-only rule whose path scope is the setting `readonly:`
- **WHEN** `mix gatehouse.rules --path openspec/specs/verification/spec.md` runs
- **THEN** it prints the read-only rule with its point and fix, and `--path lib/a.ex` does not

#### Scenario: the variables that change a rule {#verification/FR-1325/S3}
- **GIVEN** a rule naming `GATEHOUSE_BASE` and an environment table holding `GATEHOUSE_BASE` and `GATEHOUSE_GATE_SLOT_GIB`
- **WHEN** `mix gatehouse.rules --env` runs
- **THEN** it prints the table's row for `GATEHOUSE_BASE` with the rule id, and no row for `GATEHOUSE_GATE_SLOT_GIB`

#### Scenario: a session starts with its rules {#verification/FR-1325/S4}
- **GIVEN** a fixture project with the plugin enabled and no bound actor
- **WHEN** the `SessionStart` hook runs
- **THEN** its `additionalContext` holds the output of `mix gatehouse.rules --actor agent --short`, within 4096 bytes

### Requirement: `verification/FR-1326` - rules on one subject have disjoint scopes

Two rules with the same subject SHALL NOT overlap in both actor scope and
role scope; the registry check SHALL fail naming both ids and the
overlap. The platform registry SHALL declare the subject `git.push` as a
rule for the `agent` actor in role `lane` (its one push is `mix
gatehouse.lane.push` of its own `lane/*` branch) and a rule for the
`agent` actor in role `turn` and for the `orchestrator` (no push), and
the subject `commit.cadence` as one rule per role (a turn makes no
commit, the runner commits each task; a lane makes one commit at its end
through `mix gatehouse.openspec.task_commit`).

#### Scenario: two push rules that overlap fail {#verification/FR-1326/S1}
- **GIVEN** a `rules:` entry with subject `git.push`, actor `agent` and role `lane` saying "never push"
- **WHEN** the registry check runs
- **THEN** it fails naming that entry, the platform's lane push rule and the scope `agent` in `lane`

#### Scenario: a lane and a turn read different push rules {#verification/FR-1326/S2}
- **WHEN** `mix gatehouse.rules --actor agent --role lane` runs, then `mix gatehouse.rules --actor agent --role turn`
- **THEN** the first prints the lane push rule naming `mix gatehouse.lane.push` and not the no-push rule, and the second prints the no-push rule only

#### Scenario: the generated texts agree {#verification/FR-1326/S3}
- **GIVEN** Lagrange's registry after `mix gatehouse.rules --write`
- **WHEN** the generated regions of `CLAUDE.md`, the lane skill and `openspec/config.yaml` are read
- **THEN** each statement of subject `git.push` and `commit.cadence` appears once per scope, and no hand-written push or cadence line remains outside them

### Requirement: `verification/FR-1327` - no shipped skill tells an agent to write an approval trailer

The `approval_trailers` check SHALL fail naming the file and line when a
shipped skill under `priv/claude_plugin/skills/` names an approval
trailer that `Gatehouse.Base` reads (`Approved-By:`, `Approval-Rule:`,
`Person:`) outside the generated rules region. The platform registry
SHALL hold a rule with the subject `approval` scoped to the `agent`
actor saying an agent never writes an approval trailer, enforced by that
check.

#### Scenario: an approval trailer in a skill fails {#verification/FR-1327/S1}
- **GIVEN** a shipped skill line saying a commit "carries `Approved-By: orchestrator`"
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails naming the skill file and line and the rule id of subject `approval`

#### Scenario: the shipped skills pass {#verification/FR-1327/S2}
- **GIVEN** the shipped skills of this change
- **WHEN** the check runs
- **THEN** it passes, and the lane skill's generated region holds the statement that an agent writes no approval trailer

### Requirement: `verification/FR-1328` - a product overrides a rule only with a reason

A `rules: [override: [...]]` entry SHALL name a rule id, the fields it
replaces (`fix`, `statement`, `actors`, `roles`, `paths`) and a
non-empty `reason:`. Loading SHALL fail naming the entry when the reason
is missing, the id names no rule, or the rule is marked `fixed`. `mix
gatehouse.rules` SHALL print an overridden rule with the platform's
value, the product's value and the reason.

#### Scenario: an override without a reason fails {#verification/FR-1328/S1}
- **GIVEN** `rules: [override: [{"git.one_c", fix: "..."}]]`
- **WHEN** the registry loads
- **THEN** it fails naming `git.one_c` and the missing `reason:`

#### Scenario: a fixed rule refuses an override {#verification/FR-1328/S2}
- **GIVEN** an override with a reason of the rule of subject `approval`, which is marked `fixed`
- **WHEN** the registry loads
- **THEN** it fails naming the rule and `fixed`

#### Scenario: both values are shown {#verification/FR-1328/S3}
- **GIVEN** an override of the fix of `git.one_c` with `reason: "the product names its own checkout layout"`
- **WHEN** `mix gatehouse.rules` runs
- **THEN** the entry for `git.one_c` shows the platform fix, the product fix and the reason
