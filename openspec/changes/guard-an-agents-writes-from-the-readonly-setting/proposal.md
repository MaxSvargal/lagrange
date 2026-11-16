## Why

The `readonly` step (`verification/FR-1003`) grades an agent's diff at
the commit. Three kinds of write reach past it. A write that is never
committed still acts: an edited `.claude/settings.json`, a moved
`core.hooksPath`, or an unset `GATEHOUSE_ACTOR` turns off the guards for
the rest of the session. On the base branch the step ends `skipped`, so
a write there is not graded at all. And a refusal at the commit comes
after the agent built on the write, so the session pays for the work and
then for undoing it.

RESHER closed these for itself with a `PreToolUse` hook
(`.claude/hooks/protected_paths.sh` and `shell_writes.awk`, 237 checks
in `test/hooks/write_gaps_test.sh`) over its own list,
`config/readonly_paths.txt`, separate from the `readonly:` setting the
step reads. Lagrange ships no such hook, and `verification/FR-1052`
forbids one that refuses by a command's text, because a text-matching
path guard refused 44 read-only commands in one orchestration
(`remove-the-places-agents-get-stuck`, design row 5). Every product
would otherwise repeat RESHER's work and keep a second list that drifts
from the first.

## What Changes

- **A write guard in the plugin.** `gatehouse_openspec` ships
  `write-guard.sh`, a `PreToolUse` hook on `Write`, `Edit`, `MultiEdit`,
  `NotebookEdit` and `Bash` that refuses a call writing a path the
  `readonly:` setting protects, judged against the checkout that holds
  the path (`verification/FR-1226`).
- **Shell commands read as bash reads them.** Redirections, writing
  programs, directory writers and archives, text a shell or an inline
  program runs, and operands the guard cannot know
  (`verification/FR-1227`). A read that merely names a protected path
  passes.
- **Git moves read from the repository.** A checkout, merge, reset,
  cherry-pick, restore, apply, am, stash, clean or a move of the base
  ref is refused when the paths it would change include a protected one,
  and refused when they cannot be known before it runs
  (`verification/FR-1228`).
- **The guards keep themselves.** Built-in protected paths (the Claude
  settings, the git directory, the guard's own directory), git keys that
  run a program, and the `GATEHOUSE_ACTOR` variable
  (`verification/FR-1229`).
- **Product extension points.** `readonly_allow:` takes
  `{glob, reason}` entries that lift a path only when the base holds
  them too; `readonly_deny:` takes `{pattern, reason}` entries matched
  against written paths and text, for example a product's clean-room
  fingerprints. The `readonly` step reads both, so one setting drives
  the hook and the gate (`verification/FR-1230`, `verification/FR-1003`
  modified).
- **One list in every agent session.** `mix gatehouse.readonly
  --export` writes the protected set for the hook, which starts no Mix;
  the plugin's `SessionStart` runs it; the plugin's `hooks.json` and the
  loop's settings layer in `lagrange_loop` (`Lagrange.Loop.Prompt`)
  register the guard (`verification/FR-1231`).
- **The list keeps itself, and approvals pass.** While `readonly:` is
  set, the `.gatehouse.exs` that holds it is protected whatever its globs
  name, and no allow entry lifts it (`verification/FR-1226`). The step
  passes a protected path that only approval commits changed, one commit
  approving one change or several, judged by the commit's shape and not
  by its trailer alone (`verification/FR-1232`).
- **The hooks check grows.** `verification/FR-1052` (modified) permits a
  hook that refuses only writes it reads, adds quoted write signs to the
  read-only corpus, and fails when `readonly:` is set and no hook runs
  the write guard.

## Non-Goals

- Guarding reads. A product's clean-room read guard stays its own hook;
  this change does not ship or copy one.
- Writes a program makes that its command line does not show (a Mix
  task, a script, `make`). The `readonly` step over the diff stays the
  guard for them.
- A person's commands. A person runs a refused command in a terminal,
  where no hook runs, and the step only reports a person's diff.
- Letting an answered question grant a refused write
  (`run-a-person-gated-command-after-a-chat-answer`); see the design's
  open questions.
- Folding `contract-guard.sh` (`testing/FR-1035`) into the write guard.
- Adding a `readonly:` setting to Lagrange's own `.gatehouse.exs`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1226` to `verification/FR-1232`;
  modifies `verification/FR-1003` and `verification/FR-1052`.

## Impact

- `gatehouse`: `Gatehouse.Readonly` (allow and deny entries, the
  list's own file, approval commits, the export), `Gatehouse.Glob` (an ERE form), `Gatehouse.Config` (the two
  keys), `mix gatehouse.readonly` (new).
- `gatehouse_openspec`: `priv/claude_plugin/scripts/write-guard.sh` and
  `write-guard.awk` (new), `priv/claude_plugin/hooks/hooks.json`,
  `priv/claude_plugin/scripts/session-start.sh`,
  `Gatehouse.OpenSpec.HooksCheck`.
- `lagrange_loop`: `Lagrange.Loop.Prompt` settings layer.
- `docs/agents/conventions.md` (the hooks-check workarounds),
  `docs/agents/measurements.md` (the hook's time).

## Consumers

- RESHER: `.claude/hooks/protected_paths.sh` with
  `config/readonly_paths.txt` runs this guard today; RESHER moves the
  list into `readonly:`, its exceptions into `readonly_allow:`, and
  drops its parser and list.
- axonn, Reelsberry: guarded as soon as they set `readonly:`.

Cost: one more `PreToolUse` hook per tool call, about 50 ms (design D1).

Escape hatch: `readonly_allow:` with a reason lifts a path; a product
that keeps its own hook leaves `readonly:` empty, which leaves only the
built-in paths guarded.
