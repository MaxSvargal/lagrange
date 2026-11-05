## ADDED Requirements

### Requirement: `coding-loop/FR-140` - a host profile sets only where and how much, never how

Every host SHALL run the same loop code with the product's `loop:`
settings read from the base. The loop SHALL read a host profile from
the file `LAGRANGE_LOOP_HOST` names, or from
`$XDG_CONFIG_HOME/lagrange/loop_host.exs` when the variable is unset,
and SHALL use every default when no file exists. The profile SHALL hold
only the keys `name`, `root`, `database`, `service`, `lanes`, `plan`,
`weekly_tokens` and `reserve`; the loop SHALL refuse to start on a
profile holding any other key, naming the key and the file. A profile
value for `lanes`, `plan`, `weekly_tokens` or `reserve` SHALL replace
the `loop:` value on that host only, and `status` SHALL print the
profile's path and each value it supplied beside the value it replaced.

#### Scenario: a behaviour key in the profile {#coding-loop/FR-140/S1}
- **GIVEN** a host profile holding `repairs: 5`
- **WHEN** `mix lagrange.loop watch` starts
- **THEN** it refuses, naming `repairs` and the profile's path, and no run starts

#### Scenario: no profile {#coding-loop/FR-140/S2}
- **GIVEN** no file at the profile path and `LAGRANGE_LOOP_HOST` unset
- **WHEN** `status --json` runs
- **THEN** the profile block names no file, `root` is the checkout's sibling `_loop`, `service` is `none`, and the budgets equal the `loop:` values

#### Scenario: a budget from the profile {#coding-loop/FR-140/S3}
- **GIVEN** `loop: [lanes: 3]` on the base and a profile holding `lanes: 1`
- **WHEN** `status --json` runs
- **THEN** it reports lanes 1 from the profile beside 3 from `loop:`, and no second turn starts while one runs

### Requirement: `coding-loop/FR-141` - the OS service runs the command a person runs

`mix lagrange.loop setup` SHALL write a service unit for the profile's
`service`: a `launchd` user agent for `launchd`, a `systemd` user unit
for `systemd`, and nothing for `none`. The unit's command SHALL be
`mix lagrange.loop watch` with the checkout as its working directory,
with no other argument, and its environment SHALL hold only `MIX_ENV`,
`PATH` and `LAGRANGE_LOOP_HOST`, plus the environment file the operator
names for the agent CLI's credentials. `setup` SHALL print the unit's
path and the command that enables it, and SHALL NOT enable it.

#### Scenario: a systemd host {#coding-loop/FR-141/S1}
- **GIVEN** a profile with `service: systemd` and a temporary home directory
- **WHEN** `setup` runs
- **THEN** one user unit exists whose command is `mix lagrange.loop watch`, whose working directory is the checkout and whose environment names only `MIX_ENV`, `PATH`, `LAGRANGE_LOOP_HOST` and the environment file, and no service manager command ran

#### Scenario: no service manager {#coding-loop/FR-141/S2}
- **GIVEN** a profile with `service: none`
- **WHEN** `setup` runs
- **THEN** no unit file is written, and `setup` prints `mix lagrange.loop watch --detach` as the way to keep the loop running

### Requirement: `coding-loop/FR-142` - two hosts leave the same records

A parity check SHALL run one recorded scenario, a fixture product with
an approved change of two tasks, a stub agent CLI replaying recorded
sessions and a stub `mix host.deploy`, once under a local profile with
`service: none` and once under a staging-like profile with
`service: systemd` and a service-manager stub that runs the unit's
command in a temporary directory. It SHALL compare, after normalising
the host fields, every run event in order, every commit on the run's
branch and on the base with its subject, body, trailers and tree hash,
the verdict record's entries (`testing/FR-1034`), the review note on
each landed merge (`coding-loop/FR-043`), the inbox items with their
addressees, `status --json` and the staging tag, and SHALL fail naming
the first record and field that differ. The host fields SHALL be a
closed list: paths under the profile's `root` and the checkout, the
profile's `name`, the unit's name, timestamps, durations, process ids,
database ids, git author and committer identity and dates, and the
`driver` field. A record kind the check does not know, or a field
normalised outside the list, SHALL fail the check.

#### Scenario: the same records {#coding-loop/FR-142/S1}
- **GIVEN** the recorded scenario and the two profiles
- **WHEN** the parity check runs
- **THEN** both runs land the change, staging is tagged once in each, and the normalised records are equal

#### Scenario: a host that behaves differently {#coding-loop/FR-142/S2}
- **GIVEN** a build of the runner that reads `repairs` from the environment, and the staging-like run's environment setting it to 0
- **WHEN** the parity check runs over a recorded session whose first check fails
- **THEN** it fails naming the first run event that differs and its `kind` field

#### Scenario: a widened normaliser {#coding-loop/FR-142/S3}
- **GIVEN** a comparator whose host field list also holds `trailers`
- **WHEN** the parity check runs
- **THEN** it fails naming `trailers` as outside the closed list

### Requirement: `coding-loop/FR-143` - the runner sends each role fields, not instructions

The runner SHALL build every role's prompt from one set of fields, in
this order: the skill invocation line, the role, the change, the task
ids, the budget (`session_tokens`, the soft share point, the turn
limit), the role's stop rules, the escalation rule, the session's tool
list, the line naming `lagrange-lane-protocol`, and then the data the
role cannot fetch with its tools: the handoff of `coding-loop/FR-033`,
or the reviewer's inputs of `coding-loop/FR-019`. A stop rule and the
escalation rule SHALL each be one line. A role's fixed text, rendered
with every data field empty, SHALL be at most 25 lines, and SHALL hold
no line outside the fields above. The same inputs SHALL render the same
bytes on every host.

#### Scenario: a coder's first prompt {#coding-loop/FR-143/S1}
- **GIVEN** change C, batch 2.1 and 2.2, `session_tokens` 220000, and a product skill `openspec-apply-change`
- **WHEN** the runner renders the coder's first prompt
- **THEN** its first line invokes `openspec-apply-change` with C and 2.1, the fields follow in order, the line naming `lagrange-lane-protocol` precedes the handoff, and the fixed text is at most 25 lines

#### Scenario: know-how added to the builder {#coding-loop/FR-143/S2}
- **GIVEN** a build of the prompt builder whose coder text adds a line "Prefer small functions."
- **WHEN** the prompt test runs
- **THEN** it fails naming the line as outside the field list

#### Scenario: one prompt for two hosts {#coding-loop/FR-143/S3}
- **GIVEN** the same handoff, change and budget under the two profiles of `coding-loop/FR-142`
- **WHEN** the runner renders the reviewer's prompt on each
- **THEN** the two prompts are byte-identical

### Requirement: `coding-loop/FR-144` - each role runs a named skill, and the run says which

The planner and the coder SHALL run the skills `coding-loop/FR-002` and
`coding-loop/FR-017` name. The reviewer of `coding-loop/FR-019`,
`coding-loop/FR-035` and `coding-loop/FR-027` SHALL run the skill
`loop: [skills: [review:]]` names, by default `lagrange-reviewer`,
invoked by its first prompt line, with its tools unchanged. A skill
SHALL count as present when the worktree holds
`.claude/skills/<name>/SKILL.md` or a plugin the worktree's project
settings enable provides it, and a plugin's skill SHALL be invoked by
its plugin-qualified name. Each session's first run event SHALL name
every skill its prompt invokes or names, the skill's source (a worktree
path, or a plugin and its version) and the SHA-256 of the skill
directory's files read in name order. The loop SHALL refuse to start
when `lagrange-lane-protocol` is not present.

#### Scenario: the reviewer's skill from the plugin {#coding-loop/FR-144/S1}
- **GIVEN** a worktree whose project settings enable the gatehouse-openspec plugin, and no `review:` setting
- **WHEN** the reviewer of change C starts
- **THEN** its first prompt line invokes `/gatehouse-openspec:lagrange-reviewer` with C, its tools are Read, Grep and Glob, and its first run event names the skill, the plugin's version and the hash

#### Scenario: the protocol skill missing {#coding-loop/FR-144/S2}
- **GIVEN** a worktree with no `lagrange-lane-protocol` under `.claude/skills/` and no plugin providing it
- **WHEN** `mix lagrange.loop run C` starts
- **THEN** it refuses, naming `lagrange-lane-protocol`, before any paid turn

#### Scenario: a changed skill shows in the run {#coding-loop/FR-144/S3}
- **GIVEN** two coder sessions of one change, and a line added to the product's `openspec-apply-change` between them
- **WHEN** both sessions start
- **THEN** their first run events name `openspec-apply-change` with different hashes
