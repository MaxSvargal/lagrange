## Why

Lagrange has the parts of a rule system but no rule object. One rule is
written by hand in three to six places, and the copies disagree (rules
review F1, design.md, Grounding):

- "A task cannot be met as written" says "write a Spec Change Request ...
  and STOP" in `openspec/config.yaml:37-38`, "and stop" in Principle X
  (`packages/gatehouse_openspec/priv/openspec/principles.md:158-160`),
  and "continue with every task that does not depend on the answer" in
  the same file at `:241-244` and in the lane skill at `:131-133`.
- The push rule contradicts itself: `openspec/config.yaml:86` says never
  push unless the user asks in that turn, while the lane skill
  (`lagrange-lane-protocol/SKILL.md:27`) requires `mix gatehouse.lane.push`
  and says "do not weigh it against this rule" (F12). Commit and gate
  cadence disagree the same way (`openspec/config.yaml:81` "One task per
  iteration", the skill's one commit at the lane's end, the loop's
  `batch_tasks: 6`).
- The lane skill tells an agent to write an approval trailer
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:90-93`, `Approved-By: person` or `Approved-By:
  orchestrator`), two screens after it allows only `Test-Rewrite:` and
  `Co-Authored-By:` (`:51-52`) (F5).
- The stop hook tells a subagent to "Wait for each with a Monitor
  until-loop" (`stop-on-running-job.sh:36`); the skill forbids it
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:105-106`) (F13).
- An agent cannot list the rules that apply where it works; it learns
  most of them by refusal (F16).
- Rules say they are enforced by a mechanism Lagrange's own config never
  turns on, and nothing notices (F2, reported here, fixed by
  `fold-the-gate-changes-and-enforce-the-stated-rules`).

A partial registry exists and this change builds on it: the `(check:
<ref>)` and `(unenforced)` tags of `verification/FR-048` (41 and 40 tags
today), `docs/agents/unenforced-rules.ceiling` (34) and `mix docs.rules`,
the alias of `mix gatehouse.doc_rules` (`Gatehouse.DocRules`). It covers
only `CLAUDE.md` and `docs/agents/*.md`.

## What Changes

- **A rule is declared once (`verification/FR-1322`).** A
  `Gatehouse.Rule` entry holds an id, a statement, a subject, an actor
  and role scope (`agent`, `runner`, `orchestrator`, `person`; `lane`,
  `turn`), enforcement points by id, a failure policy, a fix text and an
  optional path scope. Packages contribute their rules through the
  modules `extensions:` lists; a product adds its own under `rules:` of
  `.gatehouse.exs`. A duplicate id or a security rule that fails open is
  refused when the registry loads.
- **An enforcement point names a configured mechanism
  (`verification/FR-1323`).** A point is a gate step or check id, a hook
  guard id, a loop preflight id or an OpenSpec check. A point whose id
  resolves to nothing, or whose mechanism runs with an empty setting,
  fails `mix gatehouse.openspec.check` naming the rule and the point. A
  rule with no point is unenforced and counts against
  `docs/agents/unenforced-rules.ceiling`. `(check:)` tags may cite a rule
  id.
- **The prose an agent reads is generated (`verification/FR-1324`).**
  The rules index block of `CLAUDE.md`, the rule sections of the shipped
  skills, the rules region of `openspec/config.yaml` `context:` and the
  refusal texts are written by `mix gatehouse.rules --write` from the
  registry, and a hand edit inside a generated region fails the gate.
- **`mix gatehouse.rules` lists what applies (`verification/FR-1325`).**
  `--actor`, `--role`, `--path`, `--short` and `--env` filter and shape the list;
  `--env` prints the rows of the environment table of
  `declare-gatehouse-settings-in-one-schema` (`gates/FR-037`) that a
  rule names. The plugin's `SessionStart` adds `mix gatehouse.rules
  --actor <actor> --short` to the session's context.
- **Rules on one subject have disjoint scopes (`verification/FR-1326`).**
  The push and cadence contradictions become scoped rules: a lane pushes
  only its lane branch through `mix gatehouse.lane.push`, a loop turn and
  the orchestrator push nothing, and each role's commit and gate cadence
  is one rule. Two rules on one subject whose scopes overlap fail the
  registry check.
- **No shipped skill tells an agent to write an approval trailer
  (`verification/FR-1327`).** A check fails on any approval trailer name
  in the shipped skills outside the generated region.
- **A product overrides a rule with a reason (`verification/FR-1328`).**
  `rules: [override: [...]]` changes a rule's fix or scope with a
  `reason:`; a rule marked fixed refuses any override; `mix
  gatehouse.rules` shows the platform value beside the product's.

Deleted: the hand-written rule lines these generated regions replace in
`CLAUDE.md`, the `Git` and `Harness` rule bullets of
`lagrange-lane-protocol/SKILL.md`, the push and cadence lines of
`openspec/config.yaml` `operations: apply: guidance:`, the "and STOP"
sentence of `openspec/config.yaml` `context:`, and the approval-trailer
bullet of the lane skill. `Gatehouse.DocRules` keeps its parsing and
loses its own reference resolver, which moves into the registry's.

## Non-Goals

- The settings schema and the environment table. They are
  `declare-gatehouse-settings-in-one-schema`'s; `--env` only prints its
  rows.
- A check's metadata (inputs, class, level, ledger). It is
  `rebuild-the-gates-on-one-check-kernel`'s; a rule points at a check id
  and a check never restates the rule.
- Who may write a read-only path. It is
  `guard-an-agents-writes-from-the-readonly-setting`'s; the read-only
  rule's point names its guard.
- Binding the actor. It is `know-who-drives-the-loop`'s; this change reads
  the actor it binds.
- Running hooks. `run-every-agent-guard-from-one-hook-entry` dispatches
  the guards and prints the refusal texts this change generates.
- The principles template. Principle X's "and stop" against its own
  "continue with every task" is `make-the-principles-template-product-neutral`'s
  to reconcile; principles keep the rationale and cite rule ids.
- Standing rules and holds (`keep-orchestration-state-in-one-store`).
- Turning on the switched-off mechanisms of F2
  (`fold-the-gate-changes-and-enforce-the-stated-rules`). This change
  makes the next such gap a check failure.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: ADDED `verification/FR-1322` to `verification/FR-1328`.

## Impact

- `packages/gatehouse`, the app `gatehouse`: new `Gatehouse.Rule`,
  `Gatehouse.Rules` (load, resolve, render) and `mix gatehouse.rules`;
  `Gatehouse.DocRules` cites rule ids; `Gatehouse.Config.Section` gains
  an optional `rules/0` callback; the `rules:` section is declared
  through the schema of `declare-gatehouse-settings-in-one-schema`.
- `packages/gatehouse_openspec`, the app `gatehouse_openspec`: its
  platform rules; the `rule_points` and `approval_trailers` checks in
  `Gatehouse.OpenSpec.checks/0`; the generated regions of the three
  shipped skills; `session-start.sh` adds the rules list.
- `packages/lagrange_loop`, the app `lagrange_loop`: its rules from
  `Lagrange.Loop.Config`; each `Lagrange.Loop.Preflight` refusal gains an
  id.
- `ops`, the app `ops`: a test that reads Lagrange's own generated
  regions.
- Lagrange's `CLAUDE.md` and `openspec/config.yaml` gain generated
  regions. `openspec/config.yaml` is on the escalation list, so its
  first regeneration is a person commit.
- No resource, attribute or migration.

## Consumers

- RESHER: `CLAUDE.md` holds its rules by hand today, and
  `config/readonly_paths.txt` enforces 36 paths an agent reads 7 of;
  RESHER declares its product rules under `rules:` and gets a generated
  index block.
- axonn, Reelsberry: get the platform rules listed and injected at
  `SessionStart` with no entry of their own.

Cost: two modules and one Mix task in `gatehouse`, one optional callback,
one `rules:` section, two OpenSpec checks, one line in `session-start.sh`.
Escape hatch: a product leaves `rules:` empty and keeps no generated
region; `mix gatehouse.rules` still lists the platform rules, and a
product rule may stay prose tagged `(unenforced)`.

## Depends on

`fold-the-gate-changes-and-enforce-the-stated-rules`: it turns on
`readonly:` and `tick_requires:` in Lagrange and lands the supersede
notes, so the first run of the point check here does not fail Lagrange
on gaps already known. `declare-gatehouse-settings-in-one-schema`: the
`rules:` section is declared through its schema, and `--env` prints its
environment table.

This change extends `verification/FR-048` (the citation tags and the
ceiling) and supersedes the hand-written copies of each rule. It is
extended by `run-every-agent-guard-from-one-hook-entry`,
`declare-the-blast-radius-policy`, `know-who-drives-the-loop`,
`give-each-loop-role-a-versioned-skill` and
`keep-orchestration-state-in-one-store`.
