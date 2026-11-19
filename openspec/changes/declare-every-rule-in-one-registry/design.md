## Context

See proposal.md, Why. Today a rule lives as prose in `CLAUDE.md`,
`docs/agents/*.md`, `openspec/config.yaml`, the principles template, three
shipped skills and the refusal strings of 12 plugin scripts, each written
by hand. `Gatehouse.DocRules` (`verification/FR-048`) is the only part
that ties prose to a mechanism: a rule paragraph in the `docs: [paths:]`
globs ends with `(check: <ref>)`, where `<ref>` resolves to a gate step,
a `docs: [known:]` name or a tracked file, or with `(unenforced)`,
counted against `docs/agents/unenforced-rules.ceiling`. Nothing reads the
skills, `config.yaml`, the hooks or a product's files, and a `(check:
readonly)` passes while `readonly:` is empty.

The ids a point names already exist in four places: gate step names
(`Gatehouse.Steps`, `Ops.Gates`, and after
`rebuild-the-gates-on-one-check-kernel` the check ids of its registry),
plugin hook scripts registered in `hooks.json`, the refusal strings of
`Lagrange.Loop.Preflight.check/1` (no ids yet), and the modules of
`Gatehouse.OpenSpec.checks/0`.

Extensions already declare themselves through `Gatehouse.Config.Section`
(`key/0`, `validate/1`, optional `paths/0`, `handback/3`), listed under
`extensions:` (`./.gatehouse.exs:280`: `Gatehouse.OpenSpec`,
`Lagrange.Loop.Config`).

## Goals / Non-Goals

Goals: one entry per rule; every place an agent reads a rule is rendered
from that entry; a rule that claims a mechanism the repository does not
run fails a check; an agent can ask which rules apply to it and to a
path; contradictions are scope errors the check catches.

Non-goals: see proposal.md. Design-level: the registry does not run any
mechanism; it names them. It does not change what a gate step, a guard or
a preflight check decides.

## Decisions

### D1. The entry and where it comes from

A `Gatehouse.Rule` struct: `id` (dotted, stable, such as `git.one_c`),
`statement` (one sentence), `subject` (such as `git.push`), `class`
(`security` or `convenience`), `actors` (subset of `agent`, `runner`,
`orchestrator`, `person`), `roles` (subset of `lane`, `turn`), `points`
(list of `{kind, id, needs: [setting paths]}`), `failure` (`closed` or
`open`), `fix` (text), `paths` (globs, or `{:setting, key path}`), `env`
(variable names), `fixed` (boolean).

Sources, in order: `gatehouse`'s own `Gatehouse.Rules.Platform`; each
module under `extensions:` that exports the new optional callback
`rules/0` of `Gatehouse.Config.Section`; the `rules: [entries:]` of
`.gatehouse.exs`. The `rules:` section's keys (`entries:`, `override:`)
are declared through the schema mechanism of
`declare-gatehouse-settings-in-one-schema`, not a second validator here.

Considered: one YAML file of rules. Not adopted: a package's rules would
not ship with the package, and a product could not add one without
copying the file.

### D2. A point is configured, not just named

A point resolves through the kind's resolver:

| Kind | Resolves when |
|---|---|
| `check` | the id is a gate step or check of the repository's gate lists (the check kernel's registry once it lands) |
| `guard` | the plugin's hook configuration the project enables registers the id (a script basename today; a guard id after `run-every-agent-guard-from-one-hook-entry`) |
| `preflight` | `Lagrange.Loop.Preflight.ids/0` holds the id |
| `openspec` | `Gatehouse.OpenSpec.checks/0` holds the module of that name |

and every key path in `needs:` holds a non-empty value. This is what
makes rules review F2 a failure next time: the read-only rule's point is
`{:check, "readonly", needs: [[:readonly]]}` and the fault-injection rule's
is `{:check, "task_ledger", needs: [[:openspec, :tick_requires]]}`.

Resolvers are contributed the same way as rules (a `points/0` map from
the extension), so `gatehouse` does not depend on `gatehouse_openspec` or
`lagrange_loop`. The point check is `Gatehouse.OpenSpec.RulePoints` in
`Gatehouse.OpenSpec.checks/0`, since `openspec.check` is where the
review asked it to fail.

### D3. Generated regions, checked like the usage rules

`mix gatehouse.rules --write` renders each region from the registry and
writes it between `<!-- rules:start -->` and `<!-- rules:end -->`
(inside `context:` of `openspec/config.yaml`, as lines of the block
scalar). The `rules_regions` gate step renders again and fails on any
difference, the way `mix usage_rules.sync --check` guards the managed
skill sections (`verification/FR-055`). `Gatehouse.DocRules` treats the
region as generated (its `@region_start` already skips `gates` and
`ash-derived` regions) and a paragraph inside it is cited by its rule id.

`CLAUDE.md` is a hot doc at 4732 of its 4750-byte row. Its region is the
short form (id and statement, one line each) of the rules scoped to an
agent in every role, and it replaces the hand-written lines it covers;
the byte row stays, and the full list arrives through `SessionStart`
(D5). A region over the row fails the existing byte check, which keeps
the region honest.

A skill's region is rendered per role: `lagrange-lane-protocol` holds the
`lane` rules, the reviewer skill the `turn` rules of the reviewer, the
orchestrator skill the `orchestrator` rules. Markers in the skill
(`-C`, `--no-verify`, `git stash`, `task_commit`) that
`coding-loop/FR-147` reads come from the statements, so that test keeps
passing.

### D4. Contradictions are scope overlaps

A subject groups rules about one act. Two rules with one subject whose
actor sets and role sets both intersect are an overlap and fail the
registry check (`verification/FR-1326`). The platform rules close F12:

| Subject | Scope | Statement | Point |
|---|---|---|---|
| `git.push` | agent, lane | The one push is `mix gatehouse.lane.push` of your `lane/*` branch. | none yet |
| `git.push` | agent, turn; orchestrator | Never push; the runner lands. | none yet |
| `commit.cadence` | agent, turn | Make no commit; the runner checks, commits and ticks each task. | none yet |
| `commit.cadence` | agent, lane | One commit at the lane's end through `mix gatehouse.openspec.task_commit CHANGE --ticked`. | none yet |

All four start unenforced and count against the ceiling: `mix
gatehouse.lane.push` and `task_commit` refuse inside their own tasks,
which are not one of the four point kinds. A push guard is a guard id
that `run-every-agent-guard-from-one-hook-entry` or
`install-git-hooks-from-gatehouse-only` may add; the rule then gains the
point and the ceiling falls.

`openspec/config.yaml:81` and `:86` (`operations: apply: guidance:`) are
deleted; the `context:` region carries the scoped statements.

### D5. The list an agent sees

`mix gatehouse.rules [--actor A] [--role R] [--path P] [--short] [--env]`
filters the loaded registry. `--path` matches a rule's `paths:`, reading
`{:setting, [:readonly]}` through `Gatehouse.Config`, so the read-only
rule answers "may I write P" from the same globs the guard reads.
`--env` reads the environment table of `gates/FR-037` and keeps the rows
named in some rule's `env:`; this change declares no variable.

`session-start.sh` adds the `--short` output to its `additionalContext`.
The actor is the one `know-who-drives-the-loop` binds; until it lands,
`agent`, since a session hook runs inside an agent harness and the agent
list is the stricter one.

### D6. Refusal texts

A rule's `fix` is the agent-facing text. A gate step's finding, a
preflight refusal and a hook refusal for a rule print `<id>: <fix>`
through `Gatehouse.Rules.refusal/1`. A check's own `fix` of the kernel
(`rebuild-the-gates-on-one-check-kernel`) stays its mechanical fixer.
F13 closes because the stop hook's text becomes the `turn.no_wait`
rule's fix; the hook itself moves in
`run-every-agent-guard-from-one-hook-entry`.

### D7. Approval trailers

`Gatehouse.OpenSpec.ApprovalTrailers` reads every file under
`priv/claude_plugin/skills/` and fails on a trailer name
`Gatehouse.Base` reads for an approval, outside the generated region.
The registry rule `approval.agent_writes_none` (class `security`,
`fixed: true`) points at it. The lane skill's bullet at `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:90-93`
is deleted; what an approval commit looks like is the business of
`mix gatehouse.openspec.approve`, which writes it.

### D8. Overrides

`rules: [override: [{id, fields..., reason: text}]]`. `fixed: true` is
set on the security rules (read-only paths, approvals, actor
variables); an override of one fails. Fields an override may replace:
`fix`, `statement`, `actors`, `roles`, `paths`. Considered: allow
`failure:` overrides. Not adopted: a product weakening a security rule
to fail open is the hole the class exists to close.

### Enforcement of each rule this change adds

| Rule | Mechanism |
|---|---|
| `verification/FR-1322` | `Gatehouse.Rules.load/1` raises; `mix gatehouse.rules` exits non-zero |
| `verification/FR-1323` | `Gatehouse.OpenSpec.RulePoints` in `Gatehouse.OpenSpec.checks/0`; `Gatehouse.DocRules` for tags and the ceiling |
| `verification/FR-1324` | the `rules_regions` gate step; `Gatehouse.Rules.refusal/1` |
| `verification/FR-1325` | `mix gatehouse.rules`; `session-start.sh` |
| `verification/FR-1326` | `Gatehouse.Rules.load/1` overlap check, run by the `rules_regions` step |
| `verification/FR-1327` | `Gatehouse.OpenSpec.ApprovalTrailers` in `Gatehouse.OpenSpec.checks/0` |
| `verification/FR-1328` | `Gatehouse.Rules.load/1` |

## Reuse record

- `Gatehouse.DocRules` and `mix gatehouse.doc_rules` (`verification/FR-048`,
  `FR-1001`): adopted; it keeps its parser, region skipping and ceiling,
  and its reference resolver gains rule ids. Not replaced, because its
  paragraph test is what finds prose rules outside the registry.
- `docs/agents/unenforced-rules.ceiling`: adopted unchanged; its count
  adds registry rules with no point.
- `Gatehouse.Config.Section`: adopted; one optional callback `rules/0`
  (and `points/0`), no new behaviour module for extensions.
- `Gatehouse.UsageRules` and `mix usage_rules.sync --check`
  (`verification/FR-055`): adopted as the pattern for a generated region
  and its freshness check; not reused as code, since it renders from
  `usage-rules.md` files and not from a registry.
- `Gatehouse.Brief` (`mix gatehouse.brief --gates`): considered for the
  listing. Not adopted: it prints gate steps, not rules; `--gates` keeps
  its job and `mix gatehouse.rules` names the step ids it prints.
- `Gatehouse.Registries` (`testing/FR-307`): considered for the overlap
  and dangling checks. Not adopted: it matches declared keys against
  code uses, while a point resolves against configuration.
- `Gatehouse.OpenSpec.Guards` (`openspec/guards.txt`): considered; it
  lists guarded requirement ids for spec deltas, a different object.
- `Gatehouse.Base` approval trailer parsing: adopted as the source of the
  trailer names D7 matches.

## Risks / Trade-offs

- [The first `--write` rewrites skills and `config.yaml` in one diff] ->
  one task per target; `config.yaml` goes to the person as an
  escalation, with the rendered diff.
- [A generated sentence reads worse than the hand-written one] -> the
  statement is the hand-written sentence that wins, chosen in the task
  that moves the rule; the review sees each.
- [`CLAUDE.md` over its byte row] -> D3; the region holds the short form
  and the byte check fails loudly.
- [Rule ids churn and break `(check:)` tags] -> ids are never renamed;
  a retired rule keeps its id as an alias for one release.

## Migration Plan

1. Land the registry, the platform rules and `mix gatehouse.rules` with
   no generated region (tasks 1 to 3).
2. Turn on the point check; fix or tag every red point in Lagrange.
3. Generate the regions one target at a time, deleting the hand-written
   copies in the same commit.
Rollback: drop the `rules_regions` step from the gate lists; the
generated text stays valid prose.

## Forward review

### Related changes

`mix gatehouse.openspec.related "rule registry doc rules unenforced"`:
`verification/FR-048` (extended), `verification/FR-055` (pattern
reused), `verification/FR-1083` (doc reads, unaffected). The plan's
owners: `declare-gatehouse-settings-in-one-schema` (depended on),
`rebuild-the-gates-on-one-check-kernel` (check ids a point names),
`guard-an-agents-writes-from-the-readonly-setting` (read-only rule's
guard), `know-who-drives-the-loop` (the bound actor),
`run-every-agent-guard-from-one-hook-entry`,
`declare-the-blast-radius-policy`, `give-each-loop-role-a-versioned-skill`
and `keep-orchestration-state-in-one-store` (each extends this registry).

### Options

One-way door: the rule id namespace and the `rules:` section shape are a
public interface products write against, and generated regions in
shipped skills.

Criteria, in order: one source per rule; no new dependency between
packages; a product adds a rule without forking a file; cheap at
SessionStart.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Extend `Gatehouse.DocRules` tags to carry the whole rule in prose | low | every rule's fields parsed from markdown | the prose stays the source, copies still drift | ~300 |
| B. A struct registry fed by extensions and `rules:` (chosen) | medium | linear in rules; one load per command | id churn | ~900 |
| C. A YAML rules file in the repository | medium | packages cannot ship rules | products copy it | ~600 |
| Choice | B | | | |

Switch if: a product needs a rule a struct field cannot express in two
releases; then add the field, not a second source.

### Load and time budget

Loading the registry reads `.gatehouse.exs` (already read by every
task) and calls each extension's `rules/0`: under 10 ms for 100 rules,
unmeasured. The SessionStart line adds one `mix gatehouse.rules` run to
a hook whose budget is 300 s and which already starts Mix; the first
task records it `MEASURED` in `docs/agents/measurements.md`.

### Complexity

Overlap check O(r^2) in rules per subject; today about 60 rules over
about 25 subjects. Rendering O(r) per target, 5 targets.

### Resource bounds

No process, no file handle kept. `--write` writes at most 5 files.

### Recursion and re-entry

`--write` edits `CLAUDE.md` and skills; the `rules_regions` step then
reads them. A commit hook running the step on the written files sees a
fresh region and passes. The step never writes.

### Failure and degraded mode

A registry that fails to load fails `mix gatehouse.rules`, the step and
the point check with the entry named. `session-start.sh` then injects
the load error as one line instead of the list; the session still starts.

### Security and tenancy

The registry is read-only data. Security rules cannot be made to fail
open or be overridden (D1, D8). No secret is printed; `--env` prints
variable names and docs from the table, never values.

### Public interface

New: `mix gatehouse.rules`, the `rules:` section, `Gatehouse.Rule`, the
optional callbacks `rules/0` and `points/0`, rule ids in `(check:)`
tags, the `rules:start` regions. Compatible: every `(check: step)` and
`(unenforced)` tag keeps resolving.

### Observability

`mix gatehouse.rules` prints counts by class and the unenforced count;
the ceiling note of `verification/FR-048` shows the count only falls.
The alarm is a red `RulePoints` finding naming a rule.

### Second and third step

`run-every-agent-guard-from-one-hook-entry` dispatches guards by rule id;
`declare-the-blast-radius-policy` and `keep-orchestration-state-in-one-store`
add rules; `know-who-drives-the-loop` binds the actor `--actor` reads.
At 10x rules the short list outgrows 4096 bytes; then SessionStart
prints the rules of the session's role only.

### Grounding

Checked on `draft/rules-gates` at `56e74905a`:

- `openspec/config.yaml:37-38` "write a Spec Change Request from
  ...scr.md and STOP"; `:81` "One task per iteration. Finish it and
  stop."; `:86` "Never push unless the user explicitly asks in that
  turn."
- `packages/gatehouse_openspec/priv/openspec/principles.md:158-160`
  "MUST write a Spec Change Request and stop"; `:241-244` "MUST then
  continue with every task that does not depend on the answer".
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`:
  `:16` one `-C`; `:20` never chain a commit; `:23` never `--no-verify`;
  `:30` the lane push and "do not weigh it against this rule"; `:51-52`
  only `Test-Rewrite:` or `Co-Authored-By:`; `:90-93` "carries
  `Approved-By: person` or `Approved-By: orchestrator`"; `:105-106` no
  until-loop or Monitor in a turn; `:131-133` "go on with independent
  tasks".
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/stop-on-running-job.sh:36`
  "Wait for each with a Monitor until-loop".
- `packages/gatehouse/lib/gatehouse/base.ex:414-415` the approval
  trailers `Approved-By: person`, `Approval-Rule: by-name`, `Person:`.
- `packages/gatehouse/lib/gatehouse/doc_rules.ex:32` the citation regex;
  `./.gatehouse.exs:25-31` the `docs:` section with
  `unenforced: "docs/agents/unenforced-rules.ceiling"`; the ceiling file
  holds 34; 41 `(check:` and 40 `(unenforced)` tags in `CLAUDE.md` and
  `docs/agents/*.md`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:38`
  `tick_requires: []`; Lagrange `.gatehouse.exs` sets no `readonly:`
  (rules review F2).
- `packages/lagrange_loop/lib/lagrange/loop/config.ex:100`
  `batch_tasks: 6`.
- `CLAUDE.md` 4732 bytes against its row of 4750 in
  `docs/agents/bytes.ceiling`.
