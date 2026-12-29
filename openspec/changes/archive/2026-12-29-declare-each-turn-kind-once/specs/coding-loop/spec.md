## ADDED Requirements

### Requirement: `coding-loop/FR-2179` - a turn kind is one declaration

`Lagrange.Loop.Turn` SHALL be a behaviour whose module, one per turn kind, declares:
- `entry/2`: the model entry the turn launches on, as a role of `coding-loop/FR-022`, a tier of `coding-loop/FR-2157`, or `:runner` for a turn that starts no agent CLI;
- `tools/1`: the tools the session may call;
- `prompt/2`: the prompt text, from the task and the turn's context;
- `schema/0`: the JSON schema of the turn's answer;
- `check/2`: the findings the runner derives from the answer;
- `next/2`: the step that follows each outcome, one of `:tick`, `{:turn, KIND}`, `{:park, REASON}`, `:escalate` or `:hand_back`.

`Lagrange.Loop.Turn.Registry` SHALL list every kind, and a product SHALL be able to add kinds under `loop: [turn_kinds:]`. The runner SHALL launch each turn through one function that reads the kind's declaration. That function SHALL keep today's session spend, idle-round and soft walls, the account slot and the launch window of `coding-loop/FR-1876`, whatever the kind. When the loop starts, it SHALL refuse a `turn_kinds:` module that does not implement the behaviour, and a `next/2` that names a kind the registry lacks, naming the module and the kind. Each `turn` event SHALL carry the kind's name as `kind`.

#### Scenario: a new kind needs no runner edit {#coding-loop/FR-2179/S1}
- **GIVEN** a test module `Probe` that implements `Lagrange.Loop.Turn` with `entry: :mechanical`, read-only tools and a schema with one field, and is listed under `loop: [turn_kinds:]`
- **WHEN** a task's `next/2` returns `{:turn, :probe}`
- **THEN** a session launches on the `mechanical` entry with `Probe`'s tools, prompt and schema, the `turn` event names kind `probe`, and no line of `runner.ex` names `probe`

#### Scenario: a kind naming an unknown next kind is refused at start {#coding-loop/FR-2179/S2}
- **GIVEN** a kind whose `next/2` returns `{:turn, :tirage}` and no kind `tirage` in the registry
- **WHEN** the loop starts
- **THEN** it exits before picking a task, naming the module and `tirage`

#### Scenario: the walls hold for every kind {#coding-loop/FR-2179/S3}
- **GIVEN** the `rewrite` kind and a session whose context reaches `session_tokens`
- **WHEN** the call is counted
- **THEN** the turn halts with `halt: :budget`, as a coder turn does

### Requirement: `coding-loop/FR-2180` - the runner names no turn kind

The kinds `first`, `next`, `continue`, `repair`, `restart`, `escalate`, `blocked`, `answer`, `rewrite`, `merge`, `conflict`, `plan_split` and `review` SHALL each be a module of `coding-loop/FR-2179`, and so SHALL the `gate` turn of `coding-loop/FR-2158` once it exists. Each SHALL send the prompt, model entry, tools and schema it sends today and record the events it records today, with the same names and fields. No function in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` or the modules under `packages/lagrange_loop/lib/lagrange/loop/runner/` SHALL match, compare or branch on a kind name, and no `if` on `a.role` SHALL choose a model. A test SHALL fail, naming the file and line, when one does.

#### Scenario: a migrated kind sends the same request {#coding-loop/FR-2180/S1}
- **GIVEN** each of the thirteen kinds and the recorded request each sent before this change, for one fixture task
- **WHEN** the kind's turn launches through the declaration
- **THEN** its prompt, model entry, tools and schema equal the recorded ones

#### Scenario: a branch on a kind name fails the structural test {#coding-loop/FR-2180/S2}
- **GIVEN** a line `if kind == :review` added to `runner.ex`
- **WHEN** the structural test runs
- **THEN** it fails naming `runner.ex`, the line and `review`

#### Scenario: event names stay {#coding-loop/FR-2180/S3}
- **GIVEN** a task that is repaired once and then restarted
- **WHEN** the turns run through their declarations
- **THEN** the event log holds `repair` and `restart` events with the fields they had before this change

### Requirement: `coding-loop/FR-2181` - escalation climbs a declared ladder

`loop: [ladder:]` SHALL map a tier to `{AFTER, NEXT}`, where AFTER is a number of failed checks and NEXT a tier or `:restart`. The defaults SHALL be `mechanical: {2, :standard}`, `standard: {2, :deep}` and `deep: {:repairs, :restart}`, where `:repairs` reads the `repairs:` setting. An untiered task SHALL climb the `deep` rung. The failed checks SHALL be counted per task and per tier from the event log, so a restart of the loop keeps the count. When a task's count on its current tier reaches AFTER, the next turn SHALL be the `escalate` kind on NEXT's entry in a fresh session, or the `restart` kind of `coding-loop/FR-004` on the fallback entry. The runner SHALL not compare model names to decide an escalation. A tier of the ladder with no entry in `loop: [tiers:]`, and a ladder with a cycle, SHALL be refused at config load, naming the tier.

#### Scenario: a standard task climbs to deep after two failures {#coding-loop/FR-2181/S1}
- **GIVEN** a `{tier: standard}` task whose check failed twice on `standard`, with a loop restart between the two failures
- **WHEN** the runner picks the next turn
- **THEN** an `escalate` turn launches on the `deep` entry in a fresh session

#### Scenario: two tiers on one model still climb {#coding-loop/FR-2181/S2}
- **GIVEN** `loop: [tiers: [standard: [model: "sonnet"], deep: [model: "sonnet", effort: "high"]]]` and a `standard` task that failed twice
- **WHEN** the runner picks the next turn
- **THEN** it launches on the `deep` entry at effort `high`

#### Scenario: a cyclic ladder is refused {#coding-loop/FR-2181/S3}
- **GIVEN** `loop: [ladder: [standard: {2, :deep}, deep: {2, :standard}]]`
- **WHEN** the configuration loads
- **THEN** it raises, naming `deep` and `standard`
