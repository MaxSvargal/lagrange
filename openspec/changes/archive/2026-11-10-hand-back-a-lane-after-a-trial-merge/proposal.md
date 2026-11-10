## Why

Lanes hand back work that breaks once it meets `main`, and the
orchestrator repairs it by hand. Over the last wave, 16 merged lanes
needed 5 direct fix commits on `main`, a 3-commit integration-fixer agent
and a 0.63 h renumbering agent that resolved 20 id collisions across 60
files; at least one lane handed back uncommitted work (MEASURED
2026-11-05, research-experience sections 1 and 5). The gate tiers name
the missing step: T4, "trial merge with main, re-run T2"
(`docs/agents/gates.md:14`). Nothing runs it.

The commit gate blocks the agent. The plugin's `PreToolUse` hook runs
a foreground `mix precommit` before every `git commit` with a 600 s
timeout (`packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json`,
`scripts/precommit.sh`). Agents sat blocked on gates for 9.68 of 30.35
lane-hours, and 6 of 128 foreground runs hit the tool timeout.

Lanes in Lagrange worktrees run under another repository's hooks.
Lagrange has no `.claude/settings.json` of its own (only
`examples/gatehouse_phoenix/.claude/settings.json`), so a lane started from
a RESHER session ran RESHER's `protected_paths.sh` and
`cleanroom_guard.sh`: 14 denials, several false, while Lagrange's own
plugin hooks never ran (debt 37). Agents also read 75 to 100 KB of
mandatory context before their first edit, a median of 7 minutes,
although `Gatehouse.Brief` (`packages/gatehouse/lib/gatehouse/brief.ex`)
already derives what one context needs.

## What Changes

- **The commit gate runs in the background.** A commit is made at once;
  the gate runs on it and records a verdict keyed by the commit's tree
  hash. The agent reads a short verdict (failed steps and the first
  finding). A commit on top of a red verdict is refused, naming it. The
  `readonly`, `test_integrity` and contract guards still run before the
  commit with `GATEHOUSE_ACTOR`, and the background run is skipped when
  the coding loop drives the session, since the loop runs the gate.
- **`mix gatehouse.handback`** is the one command that ends a lane. It
  refuses uncommitted work, merges the base into a throwaway worktree,
  renumbers the lane's colliding draft ids, and runs the whole-tree
  checks (`openspec.check`, layers, the wiring tests). Its verdict is
  recorded on the lane's head.
- **Draft ids are renumbered at the trial merge.** A requirement id the
  base already holds is moved to the next free id in every file of the
  lane's draft change, in one commit.
- **Lagrange has its own agent environment.** `.claude/settings.json`
  enables the gatehouse-openspec plugin and a guard that refuses an
  agent's write to `contract.yaml` with a message naming the SCR template.
  The session start names a mismatch between the session's project and
  the checkout it works in.
- **A lane starts with a brief.** `mix gatehouse.brief --change <id>`
  prints the contexts the change's tasks name, the rules for their
  paths and the gate verdict format.

## Non-Goals

- Landing on `main`. `review-and-land-a-finished-change` lands a branch
  with a compare-and-swap; it calls the same trial merge and cites this
  change's verdict record, keyed by tree hash, instead of keeping its
  own.
- Preparing deps and builds for a lane. `prepare-a-worktree-once-per-lock`
  owns that.
- Changing RESHER's hooks (debt 37's RESHER side).

## Metric

- Direct fix commits on `main` per merged lane: 5 per 16 today; target 0.
- Foreground gate time per lane-hour: 32% today; target under 10%,
  measured with the same transcript scripts.
- Id renumbering agents per wave: 1 today; target 0.
- Hook denials from another repository's hooks per wave: 14 today;
  target 0.
- Bytes read before the first edit: 75 to 100 KB today; target under
  40 KB.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1033` to `testing/FR-1036`.
- `verification`: adds `verification/FR-1031`.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/`: hooks and scripts.
- `packages/gatehouse`: `mix gatehouse.handback`, the verdict record,
  `Gatehouse.Brief` `--change`.
- `packages/gatehouse_openspec`: id renumbering.
- New `.claude/settings.json` in Lagrange; `docs/agents/gates.md` T4 row.
