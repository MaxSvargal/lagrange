## Why

An orchestrator kept its lessons of 2026-11-15 to 2026-12-14 in its own
notes (about 90 notes, a decision log and an installed copy of this
skill). The skill's "Keep learning"
(`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lessons.md:253`) asks for the notes that meet the bar
to come here through a change, and for the rest to stay local. This
change promotes the ones that recurred or cost a run into
`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lessons.md`, and points the rules
code already enforces, or approved changes will enforce, at those changes.

## Evidence

- Specs not read first: a lane was briefed to give each agent account its
  own container engine and database role while `loop-host/FR-407` and
  `coding-loop/FR-475` already make accounts a pool in one shared
  workspace; the lane cost a run and was withdrawn.
- Own session as the cost: an investigation of one account's weekly limit
  found the orchestrator's single long session (about 6000 tool calls at
  150000 to 180000 tokens of context each) spent it, not the lanes, which
  ran on other accounts.
- State from a wrapper: a shell wrapper's `git log` dropped commits while
  a gate was debugged; a check host ran a pin days behind `main` while its
  knobs were tuned (already lesson 2); old log rows named a peer as
  working after it had stopped (lesson 15).
- Installed copy: the orchestrator's user-scope copy of this skill had
  been edited by hand, kept two sections the platform had replaced, and
  lacked nine reference files `main` ships.
- Pin by text edit: a product pin raised with `sed` left `mix.lock` on the
  old sha and turned the product's `main` red.
- Deleting a base repository broke about 120 linked worktrees that pointed
  into it.
- Lanes continued on another account after a quota stop lost the work the
  first account had not pushed.
- Lane size: lanes sized by a count of tasks overflowed their session or
  left most of it unused; the context a session holds is the limit
  (`session_tokens`).

## What Changes

- **New lessons in `references/lessons.md`:** 24 cite the specs before you
  decide; 25 your own session is the largest token cost; 26 read state
  from its source; 27 change the platform skill, never your installed
  copy.
- **Lessons extended:** 2 (move a pin only with its task), 12 (size a lane
  by context), 14 (linked worktrees before a delete), 21 (name the
  practices that apply; gates never call a paid service), 22 (a continued
  lane merges the pushed branch; lanes push every commit or two).
- **Automation the notes asked for that approved changes already hold**,
  to be built, not re-drafted: `keep-each-hosts-platform-pin-at-main`
  (pin lag and `--follow-main`), `enforce-orchestrator-lessons-in-the-loop`
  (holds name their lift, plan bridges name their change),
  `resume-a-session-the-usage-limit-stopped`,
  `schedule-coder-turns-across-credentials`,
  `converge-a-loop-host-in-one-command`,
  `land-a-host-proven-train-in-one-command`,
  `name-the-run-and-the-reason-in-the-loop-commands`.
- **One gap goes to code**, as its own draft:
  `retry-a-converge-on-a-transient-host-fault`.

## Non-Goals

- Owner grants, owner preferences, host names, accounts and dates: they
  stay in the product's registers (`references/registers.md`) and the
  orchestrator's notes.
- Any change to `SKILL.md`, the specs or a tool.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lessons.md`
  only.
