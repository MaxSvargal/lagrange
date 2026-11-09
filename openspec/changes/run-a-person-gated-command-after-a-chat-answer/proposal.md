## Why

The owner asked on 2026-11-07: let the orchestrator run commands
autonomously, or after the person's answer to a question, instead of
proposing that the person run a script. This is a rule for Lagrange.

Three things in practice keep the orchestrator from doing that today:

- **No rule says who runs a person-gated command.** The orchestrator
  skill lists calls it never makes (`accept`, `reject`, `seen`,
  `resume --rule`, and others) and ends a turn by naming the command
  for the person to paste. The person then types what they already
  approved in chat.
- **A guard cannot hear the answer.** A person's "yes" to a chat question
  is in the session transcript, but no hook reads it, so a guard that
  refuses a command refuses it after the person said yes, and the
  orchestrator invents a workaround (a wrapper script, a copy of the
  file) that is worse than the command.
- **A product's path list binds another repository.** RESHER's guard
  pattern `openspec/specs/` refused a Lagrange path
  (`openspec/specs/bytes.ceiling` on `lane/land-2`) and
  `.githooks/commit-msg` in Lagrange, because the guard matched the
  pattern text against any path the session touched. A product's list
  guards that product's repository, not every checkout on the machine.

## What Changes

- **A process rule for the orchestrator.** The orchestrator (the main
  chat session; never a subagent, never a loop session with
  `GATEHOUSE_ACTOR` `agent` or `runner`) runs a person-gated command
  itself: autonomously when a standing permission the person recorded
  covers it, or after the person answers yes to a chat question that
  names that exact command. It never ends a turn by handing the person
  a script or command to paste. Each run is logged, and a commit it
  makes carries `Approved-By: person` or `Approved-By: orchestrator`
  (`coding-loop/FR-195`).
- **A hook that honours the answer.** A `PreToolUse` hook in the
  gatehouse plugin refuses a person-gated command, and allows it once
  when the transcript shows, after the person's latest message, an
  answered `AskUserQuestion` whose question carries the command and its
  digest. A changed command line, a replay, a subagent, a loop actor, or
  an answer older than the latest message is refused
  (`verification/FR-1139`, `verification/FR-1140`).
- **A fallback for a guard we do not own.** When a third-party guard
  still refuses an answered command, the orchestrator runs it in the
  person's terminal tab, which is the person's own shell, only after
  that per-command yes (`coding-loop/FR-195`).
- **A scope for path lists.** A product's protected-path list binds only
  paths inside its own repository. The plugin ships the one check, a
  product's guard calls it, and `contract-guard.sh` uses it
  (`verification/FR-1141`).

## Non-Goals

- Editing RESHER's hooks or any other product's. The scope check is
  shipped; the product's owner wires it.
- Letting a subagent or a loop session run a person-gated command, with
  or without an answer.
- Letting the hook allow what another hook refuses: a deny from any hook
  stands. That is why the terminal-tab fallback exists.
- Gating `git push` or a production deploy by default: they stay the
  person's own ask in their own message (the orchestrator skill's
  "Never" rule).
- Detecting, automatically, a turn that ended by handing the person a
  script. The skill states the rule; a metric for it is a later change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1139` to `verification/FR-1141`.
- `coding-loop`: adds `coding-loop/FR-195`.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/`: a `PreToolUse`
  hook `person-gate.sh` and its entry in `hooks/hooks.json`,
  `path-in-repo.sh`, `contract-guard.sh` using it, `session-start.sh`
  exporting the gate settings, and the orchestrator skill with a new
  reference `references/person-gated.md`.
- `Gatehouse.OpenSpec` settings: `person_gated:` and
  `standing_permissions:` under `openspec:`.
- `docs/agents/conventions.md`: a section on path lists and the scope
  check.

## Consumers

- The orchestrator of every Lagrange checkout and of every product that
  installs the plugin. Cost: none until a product lists a command under
  `person_gated:`.
- RESHER and other products: the scope check for their own guards.
  Escape hatch: do not call it; their guards keep their current reach.
