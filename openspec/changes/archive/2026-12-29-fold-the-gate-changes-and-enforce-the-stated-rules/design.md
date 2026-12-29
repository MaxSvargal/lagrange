## Context

The rules review (F2) and the gate review (F19, change 0) found the gaps
the proposal lists. Checked again on this tree:

- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:38` defaults
  `tick_requires: []`; `.gatehouse.exs` has no `tick_requires` and no
  top-level `readonly:`.
- `Gatehouse.Readonly.run/2` returns `:ok` for an empty glob list; an
  agent's finding blocks, anyone else's is reported (`Gatehouse.Actor`).
- `Gatehouse.OpenSpec.TaskLedger` reads `tick_requires` and skips a task
  marked `{no-behavior: ...}`.
- `.claude/settings.json` registers `contract-guard.sh` for
  `Write|Edit|MultiEdit|NotebookEdit`; the plugin's
  `priv/claude_plugin/hooks/hooks.json` registers `precommit.sh`,
  `actor-env.sh` and `protected-paths.sh` for Bash and no Write guard.
- `packages/gatehouse/lib/gatehouse/step.ex:49` holds the `defstruct`
  whose fields grew `reads:` and `tree:` in
  `key-each-gate-step-on-its-own-inputs`.

## Goals / Non-Goals

**Goals:**

- The platform's own repository enforces the three rules its principles
  call enforced, with configuration that exists today.
- One list of owner changes for the gate and rule machinery, and a step
  that keeps new mechanisms inside it.

**Non-Goals:**

- New guard code, a rule registry, a settings schema or a check kernel.
- Any change to a product's configuration.

## Decisions

### D1. The owner list

Each concern has one owner change; everything else folds into it.

| Concern | Owner |
|---|---|
| Settings, environment overrides, per-machine facts | `declare-gatehouse-settings-in-one-schema` |
| A check's metadata, inputs, levels, skips, ledgers | `rebuild-the-gates-on-one-check-kernel` |
| Rules, their scope and enforcement points | `declare-every-rule-in-one-registry` |
| Who may write a read-only path | `guard-an-agents-writes-from-the-readonly-setting` |
| Who the actor is | `know-who-drives-the-loop` |
| Git hooks and merge drivers | `install-git-hooks-from-gatehouse-only` |
| Claude Code hooks | `run-every-agent-guard-from-one-hook-entry` |
| Rungs | `give-every-repository-one-gate-ladder-and-lane-worker` |
| Presets | `run-lagrange-on-the-framework-preset` |
| Admission, seats, queue | `admit-every-gate-run-through-one-seat` |
| Pass records | `record-one-verdict-per-tree` |
| Blast-radius policy | `declare-the-blast-radius-policy` |

Superseded, with notes in their proposals: `ship-a-product-gate-preset`,
`write-the-product-preset-into-the-scaffold`, `keep-the-gate-seat-honest`,
`key-each-gate-step-on-its-own-inputs` (task 3.1),
`tighten-ratchets-and-produce-derived-files`,
`derive-gate-records-on-the-proven-tree` (task 3.4), and the hooks part of
`keep-one-copy-of-the-tooling`. Notes only, with no status change, where a
status change would block a nearly finished or depended-on change:
`size-local-gate-slots-by-measured-peak`,
`take-heavy-run-turns-across-a-hosts-products`,
`skip-a-precommit-the-tree-already-passed`, `make-the-gates-agree`,
`close-the-ratchet-and-surface-follow-ups`,
`run-fewer-quieter-gates-within-a-budget` and
`share-one-capacity-ledger-across-a-hosts-loops`.

### D2. Turn on the three stated mechanisms by configuration

`readonly:` lists `openspec/specs/**`, `openspec/changes/*/contract.yaml`,
`openspec/principles.md` and
`packages/gatehouse_openspec/priv/openspec/principles.md`;
`openspec: [tick_requires: ["Fault-injection:", "Caught-by:"]]`. Both are
read by steps that already run in `precommit` (`readonly`, `task_ledger`).
Enforcement mechanism: the `readonly` and `task_ledger` steps, blocking for
an agent actor, reported for a person, runner or orchestrator, and the
plugin's Bash guard (`verification/FR-1209`), which reads the same globs.

### D3. The contract guard ships with the plugin

The `hooks.json` entry is the one products load; the repository's
`.claude/settings.json` keeps `enabledPlugins` and drops its `hooks`
block, so the guard runs once. Enforcement mechanism: the plugin hook,
tested by `testing/FR-1035`'s test reading `hooks.json`.

### D4. The mechanism freeze is a framework step

`Ops.MechanismFreeze` compares the base and head of the diff:

- the field names of the `defstruct` in `packages/gatehouse/lib/gatehouse/step.ex`,
  read with `Code.string_to_quoted/1` from both versions;
- added lines under `packages/*/lib/**` and `ops/lib/**` that read an
  environment variable named by a literal starting `GATEHOUSE_` or
  `LAGRANGE_` (`System.get_env`, `System.fetch_env`, `System.fetch_env!`)
  that the base reads nowhere;
- files under `ops/baselines/` the base does not have.

A finding passes when the range's commits carry a `Change:` trailer naming
an owner, or the diff edits a file under `openspec/changes/<owner>/`. The
owner list is the step's argument in `ops/lib/gates.ex`, framework-only
code, so no package holds rules as data. An agent's finding blocks; anyone
else's is reported, like `readonly`. Enforcement mechanism: the step, in
`precommit` and `prepush`, classed `:reads`.

## Risks / Trade-offs

- **In-flight lanes may go red.** A lane that ticks a behaviour task with
  no notes now fails. That is the stated rule; the fix line names the two
  lines and `{no-behavior: ...}`.
- **The freeze may block a legitimate fix outside the list.** A person's
  commit is reported, not blocked, and adding an owner is a one-line edit
  to `ops/lib/gates.ex`.
- **Archives by an agent are refused.** The `contract.yaml` glob matches an
  archive's move. Archiving is a person's act (`openspec/config.yaml`,
  `operations: archive`), so this matches the rule.

## Forward review

### Related changes

`mix gatehouse.openspec.related "readonly tick_requires mechanism freeze"`
names `guard-an-agents-writes-from-the-readonly-setting` (it replaces the
Bash and Write guards later; this change only configures and registers
what exists) and `rebuild-the-gates-on-one-check-kernel` (it removes the
fields the freeze protects). Both depend on this change.

### Options

Two-way door: two configuration keys, one hook entry moved and one
framework step; each is undone by a one-file revert.

### Load and time budget

`readonly` and `task_ledger` already run in every `precommit`; with globs
set they read the diff's names once. `mechanism_freeze` reads the diff and
two versions of one file: under 1 s on a 100-file diff (not measured).

### Complexity

O(lines added) for the environment scan, O(1) files for the struct check.

### Resource bounds

No process, port or file beyond the gate run's own.

### Recursion and re-entry

None: the step reads git objects and writes nothing.

### Failure and degraded mode

A step that cannot read the base ends `skipped`, as `readonly` does on the
base; the commit-time gate still runs every other step.

### Security and tenancy

The read-only globs protect intent files from an agent; no secret is read.

### Public interface

No package interface changes. The plugin's `hooks.json` gains one entry
that products receive on their next plugin update.

### Observability

Each refusal names the path, the glob or the mechanism, and the owner list;
`mix gatehouse.brief --gates` lists the new step.

### Second and third step

The owners land in the order of D1; each one that archives leaves the
freeze list. When the kernel lands, the freeze reads check metadata
instead of the `defstruct`.

### Grounding

`review-rules.md` F2 and C1; `review-gates.md` F19 and change 0;
`packages/gatehouse/lib/gatehouse/readonly.ex`;
`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex`.

## Reuse record

Checked: `Gatehouse.Readonly` and `Gatehouse.OpenSpec.TaskLedger` (reused
as they are, by configuration), `Gatehouse.OpenSpec.ProtectedPaths`
(reads the same `readonly:` globs), the plugin's `hooks.json` and
`contract-guard.sh` (moved, unchanged), `Gatehouse.Base` (diff base and
`show/3` for the freeze), `Gatehouse.Actor` (blocking by actor). No
library covers a diff rule over this repository's own struct and baseline
layout; the freeze is one framework module.
