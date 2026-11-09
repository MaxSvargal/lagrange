## Context

Related changes, and what each leaves to this one:

- `let-a-product-run-its-own-development-through-the-loop`
  (`lane/product-loop`, `coding-loop/FR-212`) writes the loop's
  adoption section in `packages/lagrange_loop/README.md` and names every
  `loop:` key in its `usage-rules.md`. This change adds to that file
  only its `## Tasks` table and its opening line; whichever lands second
  rebases onto the other's text.
- `converge-a-loop-host-in-one-command` (`lane/loop-host`,
  `deployment/FR-247` to `FR-251`, `coding-loop/FR-219`) adds `kind:
  :loop_host`, `mix host.probe --loop` and `mix lagrange.loop run
  --detach`. Its rows go into `lagrange_host`'s and `lagrange_loop`'s
  tables with its tasks; `package_tasks` (`platform/FR-221`) fails that
  change if a new `@shortdoc` task has no row, so it cannot forget.
- `give-each-loop-role-a-versioned-skill` (`verification/FR-1061`) owns
  the eval shape and the live tier. `platform/FR-223` adds a skill to
  it and a deterministic tier beside it.
- `record-agent-work-in-one-event-shape` (`coding-loop/FR-171`) owns
  review findings and dispositions; `verification/FR-1156` reads a
  confirmed one with rule `platform_bypass`.
- `learn-agent-practices-from-run-metrics` adds a `PreToolUse` hook on
  `Read` and `Bash` that warns; `verification/FR-1155` adds one on
  `Write`, `Edit`, `MultiEdit` and `Bash` that refuses scripts. They
  share nothing but `hooks.json`.
- `report-cost-speed-and-quality-each-week` (`verification/FR-1133`)
  owns the review section of `mix gatehouse.metrics`; this change adds
  one line to it.

### Measurements

MEASURED 2026-11-07 on `lane/land-2` at `d59970270`: 23 packages have a
`lib/`; 153 Mix task files under `packages/*/lib/mix/tasks/`, 13 of
them in `lagrange_host` (usage rules name 10), 1 in `lagrange_loop`.
No duration claim is made; the hook reads one TSV with `grep` and is
not measured.

## Decisions

### D1. The routing data is a table in the usage rules, not a new file

The table sits in each package's `usage-rules.md` under `## Tasks`:

    | Use when | Run | Hand-rolled as |
    |---|---|---|
    | set up a server; provision a host; a dev, staging or loop server; Ansible; install the toolchain | `mix host.converge` | `apt-get`, `useradd`, `systemctl enable`, `pg_createcluster`, `ansible-playbook` |
    | upgrade PostgreSQL on a host | `mix host.pg_upgrade` | `pg_upgradecluster` |
    | check a host has what it needs | `mix host.probe` | - |

Alternatives: a `tasks.exs` beside the rules, or keys in `mix.exs`.
Rejected: a second file is a second place an agent must know to read,
while `usage_rules.sync` already copies `usage-rules.md` into the
`lagrange-framework` skill a product builds, so the table reaches that
skill's body with no new plumbing. A markdown table is parsed by one
function in `Gatehouse.Tasks`; `package_tasks` refuses a row the parser
cannot read, so the format cannot drift silently.

`Hand-rolled as` holds literal tokens, matched as whole words, not
regexes: the characters on either side of a match are not letters,
digits, `_`, `.` or `-`, so `mix host.pg_upgrade` in a script does not
match a `pg_upgrade` token. A token is something no product script needs once the command
exists; a word that is also diagnosis (`systemctl status`, `psql`) is
not a token. The initial rows of the incidents' packages:

| Package | Run | Tokens |
|---|---|---|
| `lagrange_host` | `mix host.converge` | `apt-get`, `useradd`, `systemctl enable`, `pg_createcluster`, `ansible-playbook` |
| `lagrange_host` | `mix host.pg_upgrade` | `pg_upgradecluster` |
| `lagrange_host` | `mix host.deploy`, `mix host.rollback` | `rsync`, `scp` |
| `lagrange_loop` | `mix lagrange.loop run` | `claude -p`, `claude --print` |
| `gatehouse` | `mix gatehouse.run` | `Mix.Tasks.Gatehouse.Run` |

A token belongs to the package that defines what it imitates, since
that package's own tree is exempt: `Mix.Tasks.Gatehouse.Run` is
defined in `gatehouse`, so the gate row is `gatehouse`'s, though the
bridge that defines it again in a product (RESHER 166) was a loop
bridge.

### D2. The completeness check is the public task list

A table can exist and still omit the command the agent needed, as
`host.pg_upgrade` shows. `package_tasks` therefore also fails on a Mix
task with a `@shortdoc` that no row's `Run` names: `@shortdoc` is what
puts a task in `mix help`, so it is already the package's own mark of a
public command. A task meant for the package alone drops its
`@shortdoc`. One row may name several commands, so 153 tasks need far
fewer rows.

### D3. One skill, generated, shipped in `gatehouse_openspec`

`lagrange-tasks` lives in `packages/gatehouse_openspec/usage-rules/skills/`.
Two channels already carry that directory to a product: the plugin's
`skills` list and `usage_rules`' `package_skills: [:gatehouse_openspec]`,
which `lagrange_gen.install` writes. RESHER does not depend on the
packages yet, but its sessions load the plugin, so the skill reaches it
first.

The description is "Use before writing a script, an Ansible role, a
Mix task or a module for an operational task in a project on Lagrange:"
followed by the `Use when` phrases of rows whose `Run` holds a `mix`
command, joined with `; `. Rows of code entry points
(`LiveOptimistic.pick/4`) stay in the body only: they are covered by
`lagrange-framework`, and their phrases would spend the 1024 bytes the
agentskills limit allows. The step fails over the limit instead of
truncating, because `usage_rules` truncation would drop the last
package's phrases without a word.

Alternatives: one skill per package (rejected, Non-Goals); a generated
description for `lagrange-framework` (rejected: a product's `mix.exs`
holds that description as a literal, and an upgrade would have to
rewrite it).

### D4. The table and the skill come from one task

`mix gatehouse.brief --tasks` prints; `--write` generates. The brief
already prints the generated gate and codemap tables, and one entry
point keeps the reader and the writer on one parser. The ranking is
word overlap after a fixed stop list, words of four or more letters,
so that `none` prompts can exist; it is meant to be predictable, not
clever, and the live eval measures whether agents follow it.

In a product, the rows come from the resolved dependencies'
`usage-rules.md`, so they match the versions it pins; the generated
skill body is the Lagrange tree's rows at the plugin's version.

### D5. Two controls: the tree and the moment of writing

The source rule sees what is committed: Lagrange's tree in `precommit`,
a product's tree once its `.gatehouse.exs` lists the rule, and every
product through the canary's `precommit --all`. It cannot see the
incident's scripts, which lived in a scratchpad. The hook sees every
`Write` in a session that loads the plugin, wherever the path is.

The hook refuses a script and only adds context to a command. A script
is what repeats and sprawls; a command over `ssh` is often diagnosis,
and refusing it would push the agent to wrap it in a script the hook
then refuses anyway. The escape hatch is an environment variable the
person sets when starting the session; the agent cannot set it for the
hook's process.

Where the rule runs:

| Tree | How | Since |
|---|---|---|
| Lagrange | `.gatehouse.exs` lists the module | task 3.2 |
| A new product | `lagrange_gen.install`'s default `.gatehouse.exs` | task 3.3 |
| Axonn, Reelsberry, RESHER | one line in their `.gatehouse.exs` at the pin that ships it | their upgrade |
| Every product, before pinning | the canary's `precommit --all` | with the line |

### D6. One event, three stages

`platform_bypass` carries the stage, so one counter answers both
questions: are the controls catching (`hook`, `rule`), and is anything
getting past them (`review`). The review stage is the one with a
target, because a bypass found in review is a control that did not
exist or did not fire; `agent-loop-safety`'s incident review asks
exactly that.

### D7. A rule change baselines its own hits

Today a new hygiene row lands with its existing hits reported against
a ceiling row that does not exist. `verification/FR-1157` makes the
diff that changes a rule write the row with the count, or fix the
hits; it does not change `testing/FR-053`'s rule that a count over a
written row only reports. The source rules other than hygiene already
read the whole tree when the step runs; for them the change is that the
step is planned whenever a listed rule module changes, from the
configuration rather than from the step's hand-written path list.

## Reuse record

- `Gatehouse.Brief` and its `--gates` and `--codemap` tables: the
  `--tasks` option joins them.
- `Gatehouse.SourceRules` (`forbids/4`, `files/2`, `seam/2`): the
  bypass rule is rows over its helpers, and permits are its `seams:`
  file.
- `Ops.Gates.SourceRules.UsageRules`: already fails a package with no
  `usage-rules.md`; `package_tasks` is a third rule in it.
- `Gatehouse.Steps.step(:usage_rules)` and `verification/FR-055`: the
  model for a step that fails when a generated skill lags its source.
- `gatehouse_openspec`'s `usage-rules/skills/` and the plugin's
  `skills` list: the delivery of the skill.
- `verification/FR-1061`'s `evals.json` shape and live tier: the eval.
- `hooks.json` and the `contract_guard` hook test harness
  (`test/claude_plugin/contract_guard_test.exs`): the hook and its
  tests.
- `coding-loop/FR-171` review findings, `Gatehouse.Events`, and
  `Gatehouse.OpenSpec.Metrics.Report`'s review section: the metric.
- `Gatehouse.SourceRules.TestHygiene`'s added-line map: the whole-tree
  rule only changes which rules it applies to.

## Enforcement

- `platform/FR-221`: the `package_tasks` rule in `precommit`.
- `platform/FR-222`: the `task_routing` step in `precommit`; S4 in the
  plugin test.
- `platform/FR-223`: the plugin test (deterministic tier) and the live
  suite of `verification/FR-1061`.
- `verification/FR-1154`: the `source_rules` step.
- `verification/FR-1155`: the hook itself, in the agent's execution
  path; its tests in the plugin test harness.
- `verification/FR-1156`: `metrics_test.exs`; the review stage's target
  in the targets file.
- `verification/FR-1157`: the `source_rules` step.

## Risks / Trade-offs

- A token that is also a legitimate product command refuses useful
  work. Mitigation: tokens are chosen per D1 (no diagnosis words), a
  seam row permits a file, and the hook names the command so the agent
  can ask the person.
- The skill's body is the Lagrange tree's rows, which can run ahead of
  a product's pin. `mix gatehouse.brief --tasks` in the product reads
  its own pins and is what the skills tell an agent to run.
- Word-overlap ranking misses a synonym. The eval's prompts are the
  incidents' own words, and a miss becomes a phrase in the row.

## Migration Plan

A product adds `Gatehouse.SourceRules.PlatformBypass` to its
`source_rules: [modules:]` at the pin that ships it, runs `precommit
--all` once, and deletes or permits each script it names. The hook
needs nothing.

## Open Questions

None.
