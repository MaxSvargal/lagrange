## ADDED Requirements

### Requirement: `verification/FR-1329` - one hook entry per event

The plugin's `hooks/hooks.json` SHALL register, for each event it
handles, exactly one command, the launcher `gatehouse-hook <event>`,
whose matcher is the union of the matchers its guards and handlers
declare, rendered from the registry by `mix gatehouse.rules --write` and
failing the rules region check when it differs. The dispatcher SHALL run
the guards and handlers the registry declares for the event and the
tool, in declared order, and SHALL answer with the first refusal.
Lagrange's `.claude/settings.json` SHALL register no hook of its own.
`mix gatehouse.hooks.check` SHALL fail naming each hook entry in the
project's settings or an enabled plugin's `hooks.json` that is not the
dispatcher, unless `hooks: [extra:]` names it with a `reason:`, which it
SHALL print as a note.

#### Scenario: the shipped hooks file {#verification/FR-1329/S1}
- **GIVEN** the plugin's `hooks/hooks.json` after `mix gatehouse.rules --write`
- **WHEN** it is read
- **THEN** each event holds one entry, its command is `gatehouse-hook` with the event's name, and no entry names a script under `scripts/`

#### Scenario: a settings hook fails the check {#verification/FR-1329/S2}
- **GIVEN** a fixture project whose `.claude/settings.json` registers a `PreToolUse` command `guard.sh`, once with no `hooks: [extra:]` and once with it named there with a reason
- **WHEN** `mix gatehouse.hooks.check` runs
- **THEN** the first run fails naming `.claude/settings.json` and `guard.sh`, and the second passes with a note naming `guard.sh` and the reason

#### Scenario: guards run for their tool only {#verification/FR-1329/S3}
- **GIVEN** a registry with a `Bash` guard that refuses everything and a `Write` guard that allows everything
- **WHEN** the dispatcher receives a `PreToolUse` input for `Write`
- **THEN** it allows, and the `Bash` guard is not called

### Requirement: `verification/FR-1330` - guards are compiled and each has a failure policy

A guard SHALL be a module of the `Gatehouse.Hook.Guard` behaviour
declaring its event, its matcher, its rule id and its bound, and named
by its rule's `guard:` point, and the dispatcher SHALL apply it only to
a call whose actor is in its rule's actor scope. The launcher SHALL run
the dispatcher from the checkout's compiled build, located through
`_build/gatehouse_prepared`, with no Mix start. When a guard raises or
overruns its bound, the dispatcher SHALL refuse if the rule's failure
policy is `closed` and allow with one line on stderr if it is `open`.
When the build cannot load, the launcher SHALL apply the event's
fallback policy rendered into `hooks.json` (`closed` when any guard of
the event is `closed`), refusing every call but the command its fix
names. A guard of a `closed` rule on an event whose fallback is `open`
SHALL fail the registry load.

#### Scenario: a closed guard that raises refuses {#verification/FR-1330/S1}
- **GIVEN** a guard of a `security` rule whose `judge/1` raises
- **WHEN** the dispatcher runs it on a `Bash` input
- **THEN** it answers `permissionDecision: "deny"` with a reason that begins with the rule id

#### Scenario: an open handler that raises allows {#verification/FR-1330/S2}
- **GIVEN** a `PostToolUse` handler of a `convenience` rule whose `judge/1` raises
- **WHEN** the dispatcher runs it
- **THEN** it exits 0 with no decision and writes one stderr line naming the rule id

#### Scenario: no build {#verification/FR-1330/S3}
- **GIVEN** a fixture checkout with no compiled build and a `hooks.json` whose `PreToolUse` fallback is `closed`
- **WHEN** the launcher receives `git -C /w commit -m x`, then the command its fix names
- **THEN** it refuses the first naming that command, and allows the second

#### Scenario: an actor outside the scope {#verification/FR-1330/S4}
- **GIVEN** a guard of a rule scoped to the `agent` actor that refuses every command
- **WHEN** the dispatcher receives a `Bash` input with no `agent_id`, then one with an `agent_id`
- **THEN** it allows the first and refuses the second

### Requirement: `verification/FR-1331` - a refusal carries the rule id and the fix

A guard SHALL return `:allow` or `{:deny, rule_id, detail}`, and the
dispatcher SHALL print every refusal through `Gatehouse.Rules.refusal/1`,
which begins with the rule id, holds the detail and the rule's fix text
from the registry, and is the `reason` of a `PreToolUse` or `Stop` answer.
No guard or handler module SHALL hold refusal text of its own, and the
`hook_refusals` check SHALL fail naming the module that does. The stop
guard's refusal SHALL name the running job ids as its detail and carry
the fix of the rule `subagent.wait_jobs`.

#### Scenario: the refusal text {#verification/FR-1331/S1}
- **GIVEN** the rule `git.no_verify` with the fix `Run the commit without --no-verify and fix what the hook reports.`
- **WHEN** the dispatcher refuses `git -C /w commit --no-verify -m x`
- **THEN** the reason begins `git.no_verify`, names `--no-verify` and holds the fix exactly

#### Scenario: the stop guard names no Monitor {#verification/FR-1331/S2}
- **GIVEN** a subagent transcript with one background job `b1` that has not finished
- **WHEN** the dispatcher runs the `SubagentStop` guard
- **THEN** it blocks with a reason that begins `subagent.wait_jobs`, names `b1`, holds the rule's fix, and holds no `Monitor`

#### Scenario: a guard with its own text fails the check {#verification/FR-1331/S3}
- **GIVEN** a fixture guard module returning `{:deny, "git.one_c", "x"}` and holding a string literal of 80 characters that begins `Refused:`
- **WHEN** the `hook_refusals` check runs
- **THEN** it fails naming the module

### Requirement: `verification/FR-1332` - the hook scripts become guards and handlers

The behaviour of `stop-on-running-job.sh`, `precommit.sh` and
`actor-env.sh`, and of the handlers `format-on-edit.sh`,
`scoped-tests.sh`, `background-gate.sh`, `orchestrator-handoff.sh` and
the context part of `session-start.sh`, SHALL be provided by modules the
dispatcher runs, and each scenario of `testing/FR-1033`,
`verification/FR-1050`, `verification/FR-1162` and `verification/FR-1163`
SHALL pass against the dispatcher. The actor guard and every handler
SHALL be of failure policy `open`; the commit gate guard SHALL be
`closed`. The plugin's `scripts/` directory SHALL then hold only
`gate-lib.sh`, `gate-worker.sh` and the build bootstrap of `SessionStart`.

#### Scenario: a subagent's command runs as the agent {#verification/FR-1332/S1}
- **GIVEN** a `PreToolUse` input for `Bash` with an `agent_id` and the command `mix test`
- **WHEN** the dispatcher runs
- **THEN** it answers with `updatedInput` whose command is `export GATEHOUSE_ACTOR=agent; mix test`

#### Scenario: a commit's gate runs through the dispatcher {#verification/FR-1332/S2}
- **GIVEN** a gated fixture checkout W whose gate fails
- **WHEN** the dispatcher receives `git -C W commit -m x`
- **THEN** it refuses with W's gate report, as `verification/FR-1050/S1` requires of the hook

#### Scenario: the scripts are gone {#verification/FR-1332/S3}
- **WHEN** the plugin's `scripts/` directory is listed
- **THEN** it holds `gate-lib.sh`, `gate-worker.sh` and `session-start.sh` only, and `session-start.sh` holds no `additionalContext` text of its own

### Requirement: `verification/FR-1333` - git guards judge the shell words of a command

The git guard SHALL split a `Bash` command into shell words with the
splitter `Gatehouse.OpenSpec.ProtectedPaths` uses, and SHALL judge only
the words of a `git` invocation, never the arguments of another command.
It SHALL refuse a git invocation holding `--no-verify`, `-n` given to
`commit`, or `-c core.hooksPath=` under the rule `git.no_verify`; one
holding more than one `-C`, a relative `-C` path, or run after a `cd` in
the same command under the rule `git.one_c`. It SHALL refuse a `git
commit` or `mix gatehouse.openspec.task_commit` joined to any other
command by `&&`, `||`, `;` or `|` under the rule
`git.no_chained_commit`. The three rules SHALL be of class `security`,
scoped to the `agent` actor, and the guard SHALL pass the corpus of
`mix gatehouse.hooks.check`.

#### Scenario: no hook bypass {#verification/FR-1333/S1}
- **GIVEN** a `Bash` input with an `agent_id`
- **WHEN** the command is `git -C /w commit --no-verify -m x`, then `git -C /w commit -n -m x`, then `git -c core.hooksPath=/dev/null -C /w commit -m x`
- **THEN** each is refused under `git.no_verify`

#### Scenario: one absolute -C {#verification/FR-1333/S2}
- **GIVEN** a `Bash` input with an `agent_id`
- **WHEN** the command is `git -C /w -C sub status`, then `git -C w status`, then `cd /w && git status`, then `git -C /w status`
- **THEN** the first three are refused under `git.one_c` and the fourth is allowed

#### Scenario: a commit runs alone {#verification/FR-1333/S3}
- **GIVEN** a `Bash` input with an `agent_id`
- **WHEN** the command is `git -C /w add a && git -C /w commit -m x`, then `mix gatehouse.openspec.task_commit c 1.1 | tail -3`, then `git -C /w commit -m x`
- **THEN** the first two are refused under `git.no_chained_commit` and the third is allowed

#### Scenario: words in another command pass {#verification/FR-1333/S4}
- **GIVEN** a `Bash` input with an `agent_id`
- **WHEN** the command is `grep -rn "git commit --no-verify" docs`, then `echo "cd /w && git -C a status"`
- **THEN** both are allowed
