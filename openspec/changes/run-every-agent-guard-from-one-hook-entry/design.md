## Context

See proposal.md, Why. The plugin's `hooks/hooks.json` registers seven
script entries over four events: `SessionStart` (`session-start.sh`),
`PreToolUse` on `Bash` (`precommit.sh`, `actor-env.sh`,
`protected-paths.sh`), `PostToolUse` on `Edit|Write|MultiEdit`
(`format-on-edit.sh`, `scoped-tests.sh`), on `Bash`
(`background-gate.sh`) and on every tool (`orchestrator-handoff.sh`),
and `SubagentStop` (`stop-on-running-job.sh`). Lagrange's
`.claude/settings.json` adds `contract-guard.sh` on `PreToolUse`
`Write|Edit|MultiEdit|NotebookEdit` by `$CLAUDE_PROJECT_DIR`.

Each script parses its input with `jq`, picks its own failure mode and
writes its own refusal. `protected-paths.sh` already hands its verdict
to Elixir (`Gatehouse.OpenSpec.ProtectedPaths.hook/1`, through a Mix
task), which splits shell words without regular expressions
(`verification/FR-1209`). `Gatehouse.OpenSpec.HooksCheck`
(`verification/FR-1052`) runs every `PreToolUse` Bash hook of the
project's and user's settings and of enabled plugins over a read-only
corpus.

`declare-every-rule-in-one-registry` adds `Gatehouse.Rule` (id,
statement, subject, actor and role scope, points, failure policy, fix),
the `guard:` point kind and `Gatehouse.Rules.refusal/1`.
`guard-an-agents-writes-from-the-readonly-setting` adds the write guard
(`verification/FR-1226` to `FR-1232`) and retires `contract-guard.sh`
and `protected-paths.sh`; its design names "the resident dispatcher of
`run-every-agent-guard-from-one-hook-entry`" as its later caller.

## Goals / Non-Goals

Goals: one hook entry per event; every guard judged in Elixir by its
rule; the failure mode is the rule's policy, not the script's; every
refusal starts with the rule id and carries the registry's fix; the
three unenforced git rules of the lane skill get a mechanism.

Non-goals: see proposal.md. Design-level: no guard's verdict changes
except the stop guard's text and the three new git guards.

## Decisions

### D1. The launcher

`priv/claude_plugin/bin/gatehouse-hook EVENT --fallback POLICY` is a
POSIX `sh` script of about 40 lines. It reads stdin once, finds the
checkout from the input's `cwd` (`git rev-parse --show-toplevel`, else
the `cwd`), reads `MIX_BUILD_PATH` from `_build/gatehouse_prepared` as
`scoped-tests.sh` does today, and runs

    elixir -pa "$build"/lib/*/ebin -e 'Gatehouse.Hook.main(System.argv())' -- EVENT

with the input on stdin. No Mix, no compile: a stale build is
`SessionStart`'s to refresh. When no build or no `Gatehouse.Hook` beam is
found, or `elixir` exits with a code other than 0 or 2, the launcher
applies `--fallback`: `open` exits 0; `closed` answers a deny naming
`mix compile` in the checkout, and allows exactly that command, so an
agent can repair the build. `SessionStart` runs the existing build
bootstrap of `session-start.sh` first, then dispatches its context
handlers.

Alternative: `mix gatehouse.hook EVENT`. Rejected: a Mix start is 3.7 to
11.2 s at load 103 (`guard-an-agents-writes-from-the-readonly-setting`,
D1) on every tool call.

### D2. The dispatcher and the behaviour

`Gatehouse.Hook.main/1` decodes the input, loads the registry
(`Gatehouse.Rules.load/1`, reading `.gatehouse.exs` with no Mix
project), selects the guards whose `event/0` is EVENT and whose
`matcher/0` matches `tool_name`, keeps those whose rule's actor scope
holds the call's actor (`agent` when `agent_id` is set, as
`verification/FR-1162` binds it, else `Gatehouse.Actor`), and runs each
in a `Task` with its `bound/0` (default 2 000 ms).

    @callback event() :: :session_start | :pre_tool_use | :post_tool_use | :subagent_stop
    @callback matcher() :: String.t()
    @callback rule() :: String.t()
    @callback bound() :: pos_integer()
    @callback judge(map()) :: :allow | {:deny, String.t(), String.t()} | {:rewrite, map()} | {:context, String.t()}

`:rewrite` is the actor guard's `updatedInput`; `:context` is a
`SessionStart` or `PostToolUse` handler's text. Results fold in declared
order: the first `:deny` answers; rewrites compose; contexts join. A
raise, exit or overrun becomes `{:deny, rule, "guard failed: ..."}` for
a `closed` rule and an allow plus one stderr line for an `open` one.

A guard module is listed by the `guard:` point of its rule; the registry
check of `verification/FR-1323` resolves the point to a module exporting
the behaviour.

### D3. The rendered hooks file

`mix gatehouse.rules --write` renders `priv/claude_plugin/hooks/hooks.json`
from the platform registry: one entry per event, matcher the union of
the event's guards' matchers (`PostToolUse` keeps no matcher, since
`orchestrator-handoff` reads every tool), timeout the largest of the
event's bounds rounded up (`PreToolUse` 120 s, since the commit gate
guard waits for the gate), `--fallback closed` when any guard of the
event is `closed`. The `rules_regions` step compares the file. A product
guard of a `closed` rule on an event whose shipped fallback is `open`
fails the registry load, so a product cannot add a security guard that a
missing build turns off.

### D4. The guards and handlers

| Module | Event, matcher | Rule | Policy | Replaces |
|---|---|---|---|---|
| `Gatehouse.Hook.WriteGuard` | Pre, `Bash` and `Write\|Edit\|MultiEdit\|NotebookEdit` | `readonly.agent_writes` | closed | its own entry (#5) |
| `Gatehouse.Hook.Git` | Pre, `Bash` | `git.no_verify`, `git.one_c`, `git.no_chained_commit` | closed | none (new) |
| `Gatehouse.Hook.CommitGate` | Pre, `Bash` | `gate.before_commit` | closed | `precommit.sh` |
| `Gatehouse.Hook.Actor` | Pre, `Bash` | `actor.subagent_is_agent` | open | `actor-env.sh` |
| `Gatehouse.Hook.FormatOnEdit` | Post, `Edit\|Write\|MultiEdit` | `edit.format` | open | `format-on-edit.sh` |
| `Gatehouse.Hook.ScopedTests` | Post, `Edit\|Write\|MultiEdit` | `edit.scoped_tests` | open | `scoped-tests.sh` |
| `Gatehouse.Hook.BackgroundGate` | Post, `Bash` | `gate.background` | open | `background-gate.sh` |
| `Gatehouse.Hook.Handoff` | Post, all | `orchestrator.handoff` | open | `orchestrator-handoff.sh` |
| `Gatehouse.Hook.StopJobs` | SubagentStop | `subagent.wait_jobs` | open | `stop-on-running-job.sh` |
| `Gatehouse.Hook.SessionContext` | SessionStart | `session.context` | open | context part of `session-start.sh` |

`CommitGate` keeps the commit directory resolution of
`verification/FR-1050` and starts `gate-worker.sh` as `precommit.sh`
does. Ordering in `PreToolUse` `Bash`: `Git`, `WriteGuard`,
`CommitGate`, `Actor`, so a refused command never starts a gate and the
rewrite applies last. `StopJobs` is `open` because a stop hook that
fails closed would trap a subagent; it blocks once, as today.

### D5. The git guard

`Gatehouse.Hook.Git` splits the command with
`Gatehouse.OpenSpec.ProtectedPaths.Words.tokens/1` (the splitter `ProtectedPaths`
uses), cuts it into simple commands at `&&`, `||`, `;`, `|` and
newlines, and for each simple command whose first non-assignment word
is `git`:

- `git.no_verify`: any word `--no-verify`; `-n` or a short cluster
  holding `n` after the subcommand `commit`; a `-c` whose value starts
  `core.hooksPath=`.
- `git.one_c`: two or more `-C`; a `-C` value not starting `/`; any
  earlier simple command of the line whose first word is `cd` or
  `pushd`.
- `git.no_chained_commit`: the line has more than one simple command and
  one of them is `git ... commit` or `mix gatehouse.openspec.task_commit`.

Text it cannot split is allowed (open for the parse, closed for the
rule): the parse error cannot be a refusal of a read-only command
(`verification/FR-1052`), and the command, if a commit, still meets the
commit gate. The rules are scoped to the `agent` actor, so a person's
session keeps `verification/FR-1050`'s `cd` and relative `-C`
resolution.

### D6. Refusal text has one source

The `hook_refusals` check, added to `Gatehouse.OpenSpec.checks/0`, reads
the modules under `lib/gatehouse/hook/` and fails on a binary literal of
more than 60 characters or one starting `Refused`, `Blocked` or `Do not`,
outside the moduledoc. A guard's `detail` is short and factual
(`--no-verify`, `b1, b2`); the sentence an agent acts on is the rule's
fix. The `subagent.wait_jobs` fix reads: wait for each job's completion
notice, or stop it with TaskStop, then finish.

### D7. The repository's settings

Lagrange's `.claude/settings.json` keeps `enabledPlugins` and
`extraKnownMarketplaces` and loses `hooks`. `testing/FR-1035/S1` (a
contract write refused naming the SCR template) holds through
`WriteGuard`, whose rule covers `contract.yaml`. `HooksCheck` reads the
same sources as today and fails on any entry whose command is not the
launcher, unless `hooks: [extra: [%{command: ..., reason: ...}]]` names
it.

### Enforcement of each rule this change adds

| Rule | Mechanism |
|---|---|
| `verification/FR-1329` | the `rules_regions` step over `hooks.json`; `mix gatehouse.hooks.check` |
| `verification/FR-1330` | `Gatehouse.Hook.main/1`; the launcher's fallback; `Gatehouse.Rules.load/1` for the fallback check |
| `verification/FR-1331` | `Gatehouse.Rules.refusal/1`; the `hook_refusals` check |
| `verification/FR-1332` | the moved plugin tests run against the dispatcher; a listing test of `scripts/` |
| `verification/FR-1333` | `Gatehouse.Hook.Git`; `mix gatehouse.hooks.check` corpus |

## Reuse record

- `Gatehouse.OpenSpec.ProtectedPaths.Words` and `ProtectedPaths.judge/4`: adopted; the
  git guard uses the same splitter, so the two never disagree on a
  command's words.
- `Gatehouse.OpenSpec.HooksCheck`: adopted; it gains the dispatcher-only
  rule and `hooks: [extra:]`, its corpus is unchanged.
- `Gatehouse.Rules` and `Gatehouse.Rules.refusal/1`
  (`declare-every-rule-in-one-registry`): adopted as the only refusal
  text source.
- `gate-lib.sh`, `gate-worker.sh`: kept; `CommitGate` starts the worker
  as `precommit.sh` does.
- `_build/gatehouse_prepared` stamp: adopted to find the build path.
- The existing plugin tests (`claude_plugin_actor_env_test.exs`,
  `claude_plugin_stop_test.exs`, `claude_plugin_commit_dir_test.exs` and
  the rest): kept, retargeted from a script to the launcher.
- Claude Code's own `permissions.deny`: considered for `--no-verify`.
  Not adopted: it matches command prefixes, so `git -C /w commit
  --no-verify` escapes a `git commit --no-verify` pattern.

## Risks / Trade-offs

- [A BEAM start per tool call, about 0.3 s, unmeasured] -> fewer starts
  than today's three scripts per Bash call; the task records it
  `MEASURED`; switch-if in Options.
- [A stale build judges with old rules] -> `SessionStart` refreshes the
  build; a guard change lands with a compile, as a gate change does.
- [The fallback refuses every Bash call when the build is gone] -> the
  one allowed command is the repair, named in the refusal.
- [The git guard refuses a valid workflow of a person] -> scoped to the
  `agent` actor; the person's session is unchanged.

## Migration Plan

1. Land the dispatcher, the launcher and the behaviour with no guard,
   and a `hooks.json` holding both the scripts and the launcher.
2. Move one script per task to a module, deleting the script and its
   entry in the same commit.
3. Add the git guard; then the person removes the settings hooks block.
Rollback: restore the previous `hooks.json` from git; the scripts come
back with it.

## Forward review

### Related changes

`mix gatehouse.openspec.related "hook guard dispatcher plugin hooks"`:
`verification/FR-1052` (extended), `verification/FR-1050`,
`verification/FR-1162`, `verification/FR-1163`, `verification/FR-1209`
and `testing/FR-1033` (behaviour kept), `testing/FR-1035` (kept through
`WriteGuard`). The plan's owners:
`declare-every-rule-in-one-registry` and
`guard-an-agents-writes-from-the-readonly-setting` (depended on),
`know-who-drives-the-loop` (binds the actor the dispatcher reads; until
then `agent_id` decides).

### Options

One-way door: the launcher's command line and the `Gatehouse.Hook.Guard`
callbacks are what products write guards against.

Criteria, in order: a security guard never fails open; one place per
refusal text; time per tool call; no new runtime dependency.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Keep scripts, add a shared `refuse` shell function | low | scripts grow with rules | policy stays per script | ~200 |
| B. One launcher, `elixir -pa` per call (chosen) | medium | one BEAM start per call | 0.3 s per call | ~900 |
| C. A resident dispatcher per checkout over a socket | high | near zero per call | a daemon to supervise and to kill per worktree | ~1 400 |
| Choice | B | | | |

Switch if: the dispatcher's p90 per `PreToolUse` call passes 500 ms in
`docs/agents/measurements.md`; then C, behind the same launcher.

### Load and time budget

Today a Bash call starts three scripts, one of which starts Mix
(`protected-paths.sh`). After: one `elixir` start, estimated 0.2 to 0.4 s
unmeasured, plus each guard's work. Task 1.1 records the per-call time
`MEASURED` in `docs/agents/measurements.md`.

### Complexity

Per call O(g) guards for the event, g at most 6; the git guard is linear
in the command's words.

### Resource bounds

One BEAM per call, exits when the answer is written. Each guard runs
under its bound; the event's entry timeout bounds the whole.

### Recursion and re-entry

`CommitGate` starts the gate worker, which runs `git` and `mix` outside
Claude Code, so no hook re-enters. The guards never run a Claude tool.

### Failure and degraded mode

A guard error follows its rule's policy (D2). A missing build follows
the event's fallback (D1). A registry that fails to load is a missing
build for `closed` events and an allow for `open` ones, with the load
error on stderr.

### Security and tenancy

Security rules (`readonly.agent_writes`, the git rules,
`gate.before_commit`) fail closed and cannot be overridden
(`declare-every-rule-in-one-registry`, D8). The launcher reads only the
checkout's own build; it never loads code from the input's text. No
secret is read or printed.

### Public interface

New: `gatehouse-hook`, `Gatehouse.Hook.Guard`, `hooks: [extra:]`, the
rule ids of D4. Removed: the eight scripts' paths, which no product
registers by path (`hooks.json` used `${CLAUDE_PLUGIN_ROOT}`). RESHER's
own hooks stay until it moves them.

### Observability

Each refusal starts with its rule id, so the friction ledger counts by
rule. An `open` guard's failure leaves one stderr line with the rule id;
`mix gatehouse.hooks.check` lists the dispatched guards per event.

### Second and third step

A product's guard module (RESHER's clean room guard) is declared under
its `rules:` and loaded from its build. Option C replaces the BEAM start
when the measurement asks for it.

### Grounding

Checked on `draft/rules-gates` at `56e74905a`:

- `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json`:
  seven entries over `SessionStart`, `PreToolUse` (`Bash`: precommit,
  actor-env, protected-paths), `PostToolUse` (format-on-edit,
  scoped-tests; background-gate; orchestrator-handoff) and
  `SubagentStop` (stop-on-running-job).
- `.claude/settings.json`: `hooks.PreToolUse` matcher
  `Write|Edit|MultiEdit|NotebookEdit` runs `contract-guard.sh` by
  `$CLAUDE_PROJECT_DIR`.
- `scripts/`: 12 files, 902 lines (`wc -l`).
- `scripts/stop-on-running-job.sh:36`: "Wait for each with a Monitor
  until-loop".
- `skills/lagrange-lane-protocol/SKILL.md:13-21`: one `-C`, never chain
  a commit, never `--no-verify`; `:105-106` no Monitor.
- `lib/gatehouse/open_spec/protected_paths.ex:30-50`: `hook/1` allows on
  any error (fails open).
- `lib/gatehouse/open_spec/hooks_check.ex:1-17`: the hook sources and
  the corpus.
- `openspec/specs/verification/spec.md:1055-1070`: `FR-1050` resolves
  `cd` and every `-C` for the commit gate.
