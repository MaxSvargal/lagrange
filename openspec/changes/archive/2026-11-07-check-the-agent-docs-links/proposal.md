## Why

Agent-read docs name each other and the code with relative markdown links.
Nothing checks them. When the methodology doc and the pawl harness left
this repository, `docs/agents/skills.md` kept linking
`docs/METHODOLOGY.md` and its `#when-it-is-stuck` heading, and naming `.loop/`
and `pawl:` paths; an agent that follows such a link reads nothing and
goes on without the rule the sentence promised.

- `docs.rules` checks that each rule cites a gate step or a tracked file,
  and `dead_paths` checks the paths `.gatehouse.exs` names. Neither reads
  a link in the prose, so a link to a moved or renamed file passes every
  gate.
- A sweep on 2026-11-05 of 53 agent-read markdown files (235 KB) found 2
  broken relative links, both in one doc. A throwaway script found them in
  0.29 s wall at a 1-minute load of 11 (MEASURED 2026-11-05).
- The files a link points at move often: packages are renamed, skills
  move under `priv/`, docs are split under their byte rows. The only guard
  today is a person reading.

## What Changes

- A gate step `doc_links` fails when a relative markdown link, or its
  `#anchor`, in an agent-read doc does not resolve: the target is not a
  file the repository lists, or no heading of the target has that anchor.
- The agent-read docs are the `docs: [links:]` globs of `.gatehouse.exs`:
  `CLAUDE.md`, `AGENTS.md`, `docs/agents/**`, `docs/measurements/**`,
  `packages/*/usage-rules.md` and the shipped skills under
  `packages/*/priv/claude_plugin/skills/**`.
- `precommit` runs the step on the changed docs, and on every doc when a
  changed path is gone (a deleted or renamed target breaks links in docs
  nobody touched). `prepush`, `openspec.check`'s whole-tree run and
  `--all` read every doc.

## Non-Goals

- External links (`http:`, `https:`, `mailto:`): no network in a gate.
- Prose that names a path or a skill without a link; `prompt_names`
  already reads the names a shipped prompt uses.
- Fixing a link. The finding names the file and line; a person or agent
  picks the new target, or drops the sentence.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1081` to `verification/FR-1083`.

## Impact

- `gatehouse`: new `Gatehouse.DocLinks` check, `Gatehouse.Steps.step(:doc_links)`,
  `Gatehouse.DeadPaths` (the `[:docs, :links]` key).
- `lagrange_ops`: `Ops.Gates` (one step in `precommit` after `docs.rules`),
  `Ops.DiffScope` (the step's scope), `docs/agents/gates.md` (the
  generated row, held under its byte row).
- `.gatehouse.exs`: the `docs: [links:]` globs.

## Consumers

- `.gatehouse.exs` of this repository runs it today through `Ops.Gates`.
  Cost: one `git ls-files` per run (shared once
  `scan-the-repository-once-per-gate-run` lands) and under 0.3 s of VM CPU
  for the 53 docs. Escape hatch: a product that sets no `docs: [links:]`
  gets no step, and a link that must not resolve (a template's
  placeholder) goes in a code span.
