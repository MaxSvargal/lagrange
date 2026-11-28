## Context

A Claude Code session loads skills from the project it starts in. The
orchestrator starts lane agents from the RESHER worktree, so a lane in
the Lagrange repository loads RESHER's installed `lagrange-lane-protocol`,
which `mix gatehouse.openspec.skills` copied from the Lagrange pin RESHER
had then. The platform text and the product copy diverge until something
reinstalls the copy.

## Evidence

- RESHER's installed copy,
  `.claude/skills/lagrange-lane-protocol/SKILL.md` (RESHER commit
  f64dcdc6, 2026-11-10), lines 30-31: "Never push. Never `git push`, never
  a force, never a branch delete on a remote. Pushing is a person's act."
  It is recorded in RESHER's `.gatehouse/skills.json`.
- RESHER pins Lagrange at 1446912e4 (2026-11-09), which has no
  `mix gatehouse.lane.push`; the command is in
  `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.lane.push.ex` on
  main only.
- The shipped skill on main:
  `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:30`
  to `:36` allows `mix gatehouse.lane.push` and no other push.
- `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:390`: the
  upgrade's skill step is `usage_rules.sync` alone.
- 2026-11-17: the brief of lane `drafts-1117` had to state the grant
  twice ("That push is granted") against the installed copy.

## Goals / Non-Goals

**Goals:** a granted push is made by the lane in every product; a
product's installed skills follow its pin.

**Non-Goals:** a push without a grant; moving any pin.

## Decisions

### D1. The grant is in the brief, the form is in the skill

The skill keeps "never push by hand" as the default and adds one
paragraph: when the prompt grants the lane push, that grant is the
person's act, and the lane pushes once at the end with `mix
gatehouse.lane.push`, or, where `mix help gatehouse.lane.push` fails, with
the one hand form `git -C <wt> push server HEAD:refs/heads/lane/<name>`
after it ran `mix precommit` green on that HEAD. The hand form carries the
same three checks the command makes (branch `lane/*`, clean tree, green
precommit), listed in the skill so the lane makes them. Since
`coding-loop/FR-496` is added by an unarchived change, this narrows its
"every other push stays forbidden" with a new requirement rather than a
MODIFIED one.

### D2. Reinstall after the pin moves

`Mix.Tasks.Lagrange.Upgrade.finish/4` runs `mix gatehouse.openspec.skills`
with the agents and role recorded in `.gatehouse/skills.json` (and
`skills.local.json` for the operator role) after `usage_rules.sync`, as a
step of the report. A recorded file the person edited is left and named,
as the install already does (`coding-loop/FR-130`). With no record the
step is skipped.

## Reuse

- `mix gatehouse.openspec.skills`
  (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.skills.ex:1`):
  adopted for D2 as is; it already installs, records and refuses to
  overwrite an edited copy.
- `mix gatehouse.lane.push` (`coding-loop/FR-495`): adopted as the
  preferred form in D1; not extended, since a pinned product cannot reach
  a new command before it upgrades.
- `usage_rules.sync` in the upgrade: kept; it syncs the package usage
  rules, not the plugin skills.

## Enforcement

`coding-loop/FR-518/S1` reads the shipped skill and asserts the grant
paragraph, the hand form with `server` and `refs/heads/lane/`, and that
`origin`, a force and a remote delete stay forbidden. `FR-519/S1` runs the
upgrade on a fixture product with a recorded stale skill and asserts the
file is replaced and named in the report; `S2` asserts an edited copy is
kept and named.

## Risks / Trade-offs

- The hand form can be misused without a grant. The skill text ties it to
  the grant, and `server` denies a non-fast-forward push, so the worst
  case is a lane branch pushed early.

## Open Questions

- Also have the orchestrator's lane reference tell a brief for a lane in
  another repository to name that repository's skill path, since the
  session loads its start project's copy. Pick: yes, one line in
  `lagrange-orchestrator/references/lanes.md`, added to task 1.1.
