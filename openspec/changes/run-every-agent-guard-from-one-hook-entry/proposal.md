## Why

An agent's guards are 12 shell scripts of 902 lines in
`packages/gatehouse_openspec/priv/claude_plugin/scripts/`, registered as
seven entries over four events in the plugin's `hooks/hooks.json`, plus
one more entry in the repository's own `.claude/settings.json` (rules
review F6, design.md, Grounding):

- Each script decides alone whether to fail open or closed.
  `protected-paths.sh` and `actor-env.sh` fail open on any error. A
  security guard that fails open is one broken `jq` away from no guard
  (F6).
- `.claude/settings.json` registers `contract-guard.sh` by
  `$CLAUDE_PROJECT_DIR`, beside the plugin's entries, so the Lagrange
  checkout runs a hook no product gets and `mix gatehouse.hooks.check`
  must read two sources.
- The refusal texts are hand-written per script and disagree with the
  rules: `stop-on-running-job.sh:36` tells a subagent to "Wait for each
  with a Monitor until-loop", which the lane skill forbids
  (`lagrange-lane-protocol/SKILL.md:105-106`) (F13).
- Three git rules of the lane skill have no mechanism at all: one `-C`
  per git command (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:13`), never chain a commit (`:20`), never
  `--no-verify` (`:23`). They are prose an agent learns by breaking.
- Each PreToolUse Bash call starts three scripts, one of which
  (`protected-paths.sh`) starts Mix.

`declare-every-rule-in-one-registry` gives each rule an id, a failure
policy and a fix text, and lets a rule's point name a guard. Nothing yet
runs a guard by its rule.

## What Changes

- **One hook entry per event (`verification/FR-1329`).** The plugin's
  `hooks.json` registers, per event, one command: the launcher
  `priv/claude_plugin/bin/gatehouse-hook <event>`, with the union of its
  guards' matchers. It is rendered from the registry and checked like
  the other generated regions. `mix gatehouse.hooks.check` fails on any
  hook entry outside the dispatcher, and Lagrange's
  `.claude/settings.json` registers no hook of its own.
- **Guards are compiled Elixir with a failure policy
  (`verification/FR-1330`).** A guard is a module of the
  `Gatehouse.Hook.Guard` behaviour, named by a rule's `guard:` point. The
  launcher runs the checkout's compiled build with no Mix start. When a
  guard raises, overruns its bound, or the build cannot load, a guard of
  a `closed` rule refuses and one of an `open` rule allows.
- **A refusal carries the rule id and the fix
  (`verification/FR-1331`).** Every refusal is printed by
  `Gatehouse.Rules.refusal/1`; a guard returns the rule id and a detail,
  never text of its own. The stop guard's fix names no Monitor.
- **The scripts become guards (`verification/FR-1332`).**
  `stop-on-running-job.sh`, `precommit.sh`, `actor-env.sh` and the
  handlers `format-on-edit.sh`, `scoped-tests.sh`, `background-gate.sh`,
  `orchestrator-handoff.sh` and the context part of `session-start.sh`
  become modules keeping their requirements' behaviour, and the scripts
  are deleted.
- **Real git guards (`verification/FR-1333`).** A Bash guard splits the
  command into shell words and refuses `--no-verify` (rules
  `git.no_verify`), a second or relative `-C` or a `cd` before git
  (`git.one_c`), and a commit chained to another command
  (`git.no_chained_commit`).

Deleted: the scripts named above, the hooks block of Lagrange's
`.claude/settings.json`, and the hand-written refusal strings.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: ADDED `verification/FR-1329` to `verification/FR-1333`.

## Non-Goals

- Who may write a read-only path, and the write guard's verdict. They
  are `guard-an-agents-writes-from-the-readonly-setting`'s
  (`verification/FR-1226` to `FR-1232`), which also retires
  `contract-guard.sh` and `protected-paths.sh`. This change only
  dispatches to its guard.
- The rules, their ids and their fix texts. They are
  `declare-every-rule-in-one-registry`'s.
- Binding the actor (`know-who-drives-the-loop`). The actor guard keeps
  today's `verification/FR-1162` and `FR-1163` behaviour.
- A resident hook process. Considered and deferred (design.md, Options).
- The gate worker (`gate-lib.sh`, `gate-worker.sh`); it runs gates, not
  hooks, and stays.

## Impact

- `packages/gatehouse_openspec`, the app `gatehouse_openspec`: new
  `Gatehouse.Hook` (dispatcher), the `Gatehouse.Hook.Guard` behaviour,
  guard and handler modules under `lib/gatehouse/hook/`, the launcher
  `priv/claude_plugin/bin/gatehouse-hook`, a generated `hooks/hooks.json`,
  and `Gatehouse.OpenSpec.HooksCheck` reading only the dispatcher.
  Eight scripts are deleted.
- `.claude/settings.json` of Lagrange loses its `hooks` block. It is a
  guarded path, so that edit is a person commit; `testing/FR-1035` keeps
  holding through the plugin's dispatched write guard.
- No resource, attribute or migration.

## Consumers

- `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json`
  (this repository) registers each guard script as its own entry; it
  shrinks to one entry per hook event, each calling the dispatcher.
- RESHER: its `.claude/settings.json` registers `.claude/hooks/protected_paths.sh` and
  `.claude/hooks/cleanroom_guard.sh` beside the plugin. RESHER moves the
  read-only part to the guard of
  `guard-an-agents-writes-from-the-readonly-setting` and keeps the clean
  room guard as a product guard module under its own `rules:`.
- axonn, Reelsberry: get one entry per event and the git guards with no
  entry of their own.

Cost: one dispatcher module, one behaviour, about ten guard and handler
modules, a 40-line launcher, one generated file; eight scripts deleted.
Escape hatch: a product keeps a hook of its own by naming it under
`hooks: [extra: [...]]` with a `reason:`; `mix gatehouse.hooks.check`
then prints it as a note instead of failing.

## Depends on

`declare-every-rule-in-one-registry`: the rule ids, failure policies,
fix texts, `guard:` points and `Gatehouse.Rules.refusal/1` this change
dispatches by. `guard-an-agents-writes-from-the-readonly-setting`: its
write guard is the first dispatched security guard, and its retirement
of `contract-guard.sh` and `protected-paths.sh` empties the repository's
settings hooks.

This change extends `verification/FR-1052` (the hooks check),
`verification/FR-1162` and `FR-1163` (the actor hook), `testing/FR-1033`
(the commit gate hook) and `testing/FR-1035` (a checkout's own hooks),
keeping their scenarios.
