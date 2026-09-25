# Domain Docs

How the engineering skills should consume this repo's domain documentation. The
documentation already exists, under `openspec/`. Do not build a second copy of it.

## Before exploring, read these — in this order

1. **`openspec/principles.md`** — binding. Twelve principles. Where anything else
   conflicts with it, it wins.
2. **`openspec/config.yaml`** — the injected seam. Its `context:` block is delivered
   into every artifact prompt, so it carries the rules an agent must not miss: the
   read-only set, blast radius to autonomy, the capability list, the ID namespaces.
   `docs/agents/conventions.md` elaborates the rest: stack, layout, naming and ID
   detail in full, Elixir conventions, gate tiers.
3. **The Ash resources themselves**, under `apps/axonn/lib/axonn/<Domain>/`. **The DSL is
   the specification.** Attributes, types, constraints, identities, relationships, actions,
   policies, multitenancy and state machines are declared, never described. Read the
   declaration before you read prose about it.
4. **`openspec/specs/<capability>/`** — the source of truth for current behavior, carrying
   only the residue the DSL cannot express: cross-resource invariants, timing and
   propagation, quota semantics, sandbox lifecycle, generation pipeline behavior.
5. **`openspec/adr/`** — decisions that outlived their change.
6. **`openspec/changes/<id>/`** — if work is in flight in the area, its `proposal.md` and
   `design.md`. `openspec/changes/archive/` is the record of what shipped.

Moduledocs in this codebase cite requirement IDs, record what was MEASURED, and mark
load-bearing decisions. Point at them rather than restating them.

## Do not create parallel structures

There is no `CONTEXT.md`, no `CONTEXT-MAP.md`, and no `docs/adr/` in this repo, and none
should be created; `.claude/hooks/guard-forbidden-docs.py` refuses the write.
Where a skill reaches for one:

| Skill reaches for | Write to instead                        |
| ----------------- | --------------------------------------- |
| `CONTEXT.md`      | `docs/agents/conventions.md`            |
| `CONTEXT-MAP.md`  | the capability table in `docs/agents/conventions.md` |
| `docs/adr/`       | `openspec/adr/`                         |

`/domain-modeling` applies here unchanged in spirit — only its destinations move.

## Use the capability vocabulary

There are nine capabilities. Eight are declarative, and `config/config.exs`'s
`ash_domains` is the authoritative list for those: `accounts`, `agents`, `sandbox`, `tenancy`, `metering`, `routing`,
`model-access`, `design`. `Project` lives inside `sandbox`; there is no `projects`
capability. There is no `deploy`, `preview`, `billing`, `storage`, `adapters`,
`observability` or `verification` domain. The ninth is `studio`, which has no domain:
`Axonn.Studio` is deliberately the composition module `axonn_web` calls and owns no
resource, so `studio` is prose-primary and graded by its scenarios alone.

Naming a capability that does not exist is a defect, not a proposal. If the concept you
need has no home in the table, that is the finding — say so rather than inventing one.

Requirement and scenario IDs are namespaced and **permanent**. `008-FR-013a` keeps its
prefix wherever it lands. Never renumber. Two namespaces exist and picking the wrong one
falsifies the record: `NNN-FR-xxx` means a Spec Kit spec stated it; `<capability>/FR-xxx`
means it was first stated in the capability spec.

## Restating a declared fact is a defect

Principle III exclusivity: if `mix openspec.ash.sync` can derive it, writing it again in
prose is a defect, not coverage. A scenario asserting a declared constraint is a defect,
not a test. This applies to skill output as much as to spec text.

## Flag conflicts

If your output contradicts an ADR, surface it explicitly rather than silently overriding:

> _Contradicts ADR-0001 (bound the stage dispatch), but worth reopening because…_

If your output contradicts `openspec/principles.md`, do not proceed. The principles are
binding, and a change that needs one relaxed is a change to that document — raised as such,
by a human.
