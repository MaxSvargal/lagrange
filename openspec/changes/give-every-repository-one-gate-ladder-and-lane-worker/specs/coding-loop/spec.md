## ADDED Requirements

### Requirement: `coding-loop/FR-161` - the skills install writes a lane-worker agent generated from the product's settings

The gatehouse-openspec plugin SHALL ship a template
`priv/claude_plugin/agents/lane-worker.md.eex`, under 60 lines and with
no Cyrillic. `mix gatehouse.openspec.skills --agents claude`
(`coding-loop/FR-128`) SHALL render it into `.claude/agents/lane-worker.md`
at the chosen scope and record it in `.gatehouse/skills.json`. The
rendered file SHALL hold Claude Code agent front matter with `name:
lane-worker` and a description, and a body that: directs the agent to
follow `lagrange-lane-protocol`; lists each path pattern of
`lane_worker: [never_open:]` as never to be read; lists each
`readonly:` path as never to be written; states the text rule from
`text:`; gives each line of `commits: [trailers:]` as the trailer of
every commit; names the four rungs of `gates/FR-006` and when each is
run; gives the hand-back heading of the protocol skill; tells the agent
to decide and record rather than ask, putting a question for a person
in the hand-back; and appends `lane_worker: [notes:]` verbatim. A key
the settings do not set SHALL leave its section out.

#### Scenario: rendered from Lagrange's settings {#coding-loop/FR-161/S1}
- **GIVEN** a fixture `.gatehouse.exs` with `readonly: ["openspec/specs/**"]`, `text: [cyrillic: :forbid]`, `commits: [trailers: ["Co-Authored-By: A <a@example.com>"]]` and `lane_worker: [never_open: ["*/cleanroom/**"]]`
- **WHEN** `mix gatehouse.openspec.skills --agents claude` runs
- **THEN** `.claude/agents/lane-worker.md` has `name: lane-worker`, names `lagrange-lane-protocol`, `openspec/specs/**`, `*/cleanroom/**`, the trailer line and the four rungs, and `.gatehouse/skills.json` records it

#### Scenario: an unset key leaves its section out {#coding-loop/FR-161/S2}
- **GIVEN** a fixture `.gatehouse.exs` with no `commits:` and no `lane_worker:`
- **WHEN** the install runs
- **THEN** the rendered file has no trailer section and no never-open section, and still names the protocol skill and the rungs

#### Scenario: the template's limits {#coding-loop/FR-161/S3}
- **GIVEN** the shipped `lane-worker.md.eex`
- **WHEN** the plugin test runs
- **THEN** it has fewer than 60 lines and no Cyrillic, and holds the markers of the never-ask and hand-back sections

### Requirement: `coding-loop/FR-162` - a lane-worker file out of step with its sources is reported, never overwritten

`mix gatehouse.openspec.skills --check` SHALL report the lane-worker
file when its content differs from a fresh render of the template and
the current `.gatehouse.exs`, naming the file and the fix `run mix
gatehouse.openspec.skills --agents claude`. When the file differs from
the content the install last recorded, the install SHALL report it as
edited by hand and leave it (`coding-loop/FR-129`). `mix
gatehouse.ladder --check` SHALL include the same finding.

#### Scenario: a settings change makes it stale {#coding-loop/FR-162/S1}
- **GIVEN** an installed lane-worker file, then a new trailer line added to `commits: [trailers:]`
- **WHEN** `mix gatehouse.openspec.skills --check` runs
- **THEN** it exits non-zero naming `.claude/agents/lane-worker.md` and the fix, and a following install rewrites the file with the new trailer

#### Scenario: a hand edit is kept {#coding-loop/FR-162/S2}
- **GIVEN** an installed lane-worker file with a line added by hand
- **WHEN** the install runs
- **THEN** it reports the file as edited, exits non-zero, and the file keeps the added line

### Requirement: `coding-loop/FR-163` - a lane brief holds the task, not the rules the agent definition carries

The orchestrator skill's lane reference SHALL direct the orchestrator to
start each lane as the `lane-worker` agent when the product has
`.claude/agents/lane-worker.md`, with a brief holding only: the change,
the worktree path and branch, the task ids, the budget, the reserved
ids, and the data of `mix gatehouse.brief`. A plugin test SHALL fail
when the lane reference or the orchestrator skill tells the orchestrator
to put into a lane's brief a rule the template carries, found by the
template's rule markers (`--no-verify`, `git stash`, `-C`, the trailer
key, the never-open and read-only headings, the text rule).

#### Scenario: the reference names the agent {#coding-loop/FR-163/S1}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md`
- **WHEN** the plugin test runs
- **THEN** it names `lane-worker` and lists the brief's fields, and holds none of the template's rule markers inside the brief's field list

#### Scenario: a restated rule fails {#coding-loop/FR-163/S2}
- **GIVEN** a copy of the lane reference whose brief field list gains the line `never pass --no-verify`
- **WHEN** the plugin test's check runs over the copy
- **THEN** it fails naming the line and the template section that carries the rule
