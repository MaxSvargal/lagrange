## Why

The owner asked (translated) to port the orchestrator's working memory into
the platform itself, so that other orchestrators use it and keep learning,
with only the most important parts. Today that memory lives in one
orchestrator's local notes and in hand edits to its installed skill copy;
a new orchestrator session, or one for another product, starts without it.

What the platform ships now:

- The orchestrator skill teaches the role, the cycle, holds and lanes
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:66`),
  but no lesson set, no lane brief, and no pointer to the ledger as the
  decision log, although the ledger is built
  (`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:5`).
- Gate failures already learn by themselves: a journal, the committed
  ledger `openspec/lessons.tsv` (`packages/gatehouse/lib/gatehouse/lessons.ex:15`)
  and `mix lagrange.lessons`. Process lessons, the ones about waits,
  briefs, delivery, landings and decisions, have no home and no path in.
- The installed copy an orchestrator used had sections the source lacks
  (delivery and effect, proposing costly rule changes, hotfixes under a
  grant, fixing bugs unasked); a reinstall would drop them.
- The shipped SKILL.md is capped under 300 lines
  (`packages/gatehouse_openspec/test/claude_plugin_test.exs:182`), so new
  text goes to references.

A triage of the 62 notes kept 22 lessons that prevented or would have
prevented the costliest failures (hours of idle hosts, lost lane runs,
undeployed fixes, red trains), moved four rules to code
(`enforce-orchestrator-lessons-in-the-loop`) and dropped the rest as
already enforced, or as host, owner or product facts.

## What Changes

- **`coding-loop/FR-1900`: the orchestrator skill ships its lessons, a
  lane brief template and the registers.** Three new references in
  `lagrange-orchestrator/references/`: `lessons.md` (numbered lessons, each
  a bold rule with a `Why:` and a `How:` line, and a "Keep learning"
  section that names `mix lagrange.lessons` and the bar for a new lesson),
  `lane-brief.md` (the house rules every lane brief carries, with
  placeholders, written through a quoted heredoc) and `registers.md` (the
  decision log through `mix lagrange.loop ledger`, holds, plan items, and
  the standing grants pattern). SKILL.md names all three, reads the
  lessons and registers at the start of a session, and its references list
  names them.
- **`coding-loop/FR-1901`: the cycle checks delivery.** SKILL.md holds a
  "Delivery and effect" section and the cycle's landing step runs it; the
  "Decide or ask" section says found defects are fixed, not asked about.
- The "Parallel work" section is shortened to keep SKILL.md under its cap;
  no rule in it is dropped.

## Non-Goals

- The rules code should hold: `enforce-orchestrator-lessons-in-the-loop`.
- The lane start command and its rules file (`start-a-lane-agent-on-a-host-from-a-brief`,
  `coding-loop/FR-830`): the brief template points to it.
- Any owner's grants, hosts, accounts or products: the references carry
  patterns only.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1900` and `coding-loop/FR-1901`.

## Impact

- App: gatehouse_openspec (the skill's files and their tests).
- Files: `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`
  and three new files beside `references/holds.md`.
- Operator: `mix gatehouse.openspec.skills --check` in a product reports
  the three new files as missing until the next install.

## Consumers

- The orchestrator skill installed in each product (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`).
  - Cost: three reference files, about 350 lines in all.
  - Escape hatch: a product may leave the references unread; nothing gates on them.
