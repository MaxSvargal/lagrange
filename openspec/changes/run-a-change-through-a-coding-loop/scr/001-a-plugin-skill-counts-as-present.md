# SCR-001: `coding-loop/FR-002` sees a skill only under `.claude/skills/`

Status: decided
Decision: accepted as proposed (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-002`
Iterations affected: 0 (raised while specifying `run-the-loop-the-same-on-every-host`)
Cost to date on this criterion: $0.00

## Current text

> When the worktree holds no such skill under `.claude/skills/`, the
> prompts SHALL hold the loop's built-in text instead: the task's text,
> the brief of the contexts it names and, in a session's first prompt,
> the handoff; the fallback SHALL be a run event.

## Why the loop cannot satisfy it

The gatehouse-openspec plugin ships `openspec-apply-change`,
`openspec-propose` and `openspec-update-change` under its
`usage-rules/skills/`, and a product that enables the plugin gets them
without copying them into `.claude/skills/`. Read as written, FR-002
gives such a product's coder the built-in text although the skill its
people run is loaded in the same session. The owner's decision of
2026-11-05 (all know-how in versioned skills, the same instructions on
every host) and `coding-loop/FR-144` count a skill an enabled plugin
provides as present; the two texts disagree for every product that
takes the skills from the plugin, which is the install path
`ship-the-orchestrator-skill` documents.

## Fault layer

Spec

The requirement names one source of skills where the agent CLI loads
two.

## Proposed replacement

> When neither the worktree's `.claude/skills/` nor a plugin the
> worktree's project settings enable holds such a skill, the prompts
> SHALL hold the loop's built-in text instead: the task's text, the
> brief of the contexts it names and, in a session's first prompt, the
> handoff; the fallback SHALL be a run event. A plugin's skill SHALL be
> invoked by its plugin-qualified name.

S3's GIVEN becomes: "a worktree with no skill the setting names, in
`.claude/skills/` or in an enabled plugin".

## Behavior change?

**YES**

A product with the plugin enabled and no copy under `.claude/skills/`
gets its skill invoked instead of the built-in text. The owner decides;
FR-002/S2 and S3 pass under both texts for a skill under
`.claude/skills/`.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the sentence above and S3's GIVEN)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `coding-loop/FR-002/S3`

## Alternatives considered

- Copy the plugin's skills into each product's `.claude/skills/`.
  Rejected: two copies of one skill drift, and the plugin's version no
  longer says which text ran.
- Keep the built-in text as the default. Rejected by the owner's
  decision that no prompt is assembled in Lagrange code.

## Decision

Decided 2026-11-05: accepted as proposed (owner, 2026-11-05): a skill an
enabled plugin provides counts as present. Applied to
`specs/coding-loop/spec.md` (`coding-loop/FR-002`'s fallback sentence,
the plugin-qualified name, and S3's GIVEN) and to `design.md`'s
"product's own skill" decision. Task 1.5 extends the tests of
`coding-loop/FR-002/S2` and `S3` with a plugin worktree. `contract.yaml`
does not change: S2 and S3 keep their test file.
