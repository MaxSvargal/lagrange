## Why

RESHER keeps its own contract grader and Ash doc sync:
`tools/gates/contract.ex` (572 lines), `contract_verify.ex` (758),
`ash_model.ex` (432), `ash_sync.ex` (258) and the tasks
`resher.contract.verify` (287) and `openspec.ash.sync` (220). It cannot
run `mix gatehouse.openspec.ash_verify` and `mix
gatehouse.openspec.ash_sync` in their place, because the package grades
and renders less than its contracts state:

- The vocabulary (`ash_verify/vocabulary.ex:13-23`) has no contract-level
  `non_goals`, `escape_hatches` or `coverage_keys`, no resource-level
  `removed`, `relationships` or `state_machine`, and none of the Ash keys
  `primary_key?`, `primary?`, `manual?`, `upsert?`, `upsert_identity`,
  `nils_distinct?`, `where`, `data_layer` and constraint `min`/`max`. Each
  is exit 3 today.
- The facts (`ash_verify/facts.ex:22-33`) hold a policy count and no
  relationship, state machine, transition, single policy or embedded
  resource.
- Creep (`ash_verify/creep.ex:21-49`) sees only an added fact. A changed
  or removed fact, a changed path under a non-goal and an undeclared
  escape hatch pass.
- Nothing lets a product say which facts its resource extension adds, so
  a tenancy attribute, a paper-trail version resource or an
  `archived_at` attribute is creep on every resource.
- Nothing grades `coverage_keys` against a product's registry.
- The sync (`ash_sync.ex:233-253`) renders prose with an inline
  escape-hatch note per action. It has no checksum, so a hand edit inside
  the region reads as stale, and no fact table, so
  `verification/FR-992` (creep against the base ref's sidecar, approved in
  `grade-a-products-process-in-gatehouse-openspec`) has nothing to parse.

## Overlap with approved changes

- `move-the-ash-contract-verifier-into-the-framework` moved the grader and
  says "nothing flags escape hatches" (proposal, What Changes). None of
  the gaps above is in it. This change builds on its modules.
- `keep-one-copy-of-the-tooling` task 2.1 moves the `openspec.*` group.
  The sync and the grader are already in `gatehouse_openspec`; nothing
  here is in that task.
- `grade-a-products-process-in-gatehouse-openspec` covers product keys
  such as `paper_trail: true` (`verification/FR-991`), the base-ref
  baseline (`verification/FR-992`) and the gate mode
  (`verification/FR-993`). This change does not repeat them. Its fact
  table is the sidecar form `verification/FR-992` reads. That change
  keeps "grading a product's coverage registry" a product step; here the
  registry stays the product's and the package only calls it (design.md,
  D4).

## What Changes

- The grader grades the keys listed in Why (`verification/FR-1217`).
- `Gatehouse.OpenSpec.AshVerify.Facts` adds relationships, state machines
  and their transitions, each policy by ordinal, the new Ash properties
  and the embedded resources a domain reaches (`verification/FR-1218`).
- A product lists modules of the behaviour
  `Gatehouse.OpenSpec.AshVerify.Implicit` under `ash_verify: [implicit:]`;
  the facts they name are never creep and are still graded when declared.
  The package ships `Gatehouse.OpenSpec.AshVerify.Implicit.Ash` for what
  Ash itself adds (`verification/FR-1219`).
- Creep also reports a modified fact, an undeclared removal, a changed
  path under a `non_goals` glob and an escape hatch no `escape_hatches[].at`
  names (`verification/FR-1220`).
- A product names a module of the behaviour
  `Gatehouse.OpenSpec.AshVerify.CoverageRegistry` under
  `ash_verify: [coverage_registry:]`; a coverage key it does not hold is
  exit 3 (`verification/FR-1221`).
- Each derived region opens with a SHA-256 line and holds, per resource,
  a fact table and an escape-hatch table. `--check` names a hand edit
  apart from a stale region, and `AshSync.parse/1` reads a region back
  into facts (`verification/FR-1222`).

## Non-Goals

- Product keys, the base-ref baseline and the gate mode
  (`grade-a-products-process-in-gatehouse-openspec`).
- RESHER's alias spellings (`global: true` on a resource,
  `multitenancy: {global: true}`, `multitenancy: {embedded: true}`). The
  package spells Ash's options; see design.md, Open questions.
- Picking the change from a branch name, and a baseline from archived
  contracts for a resource no sidecar holds. Both stay product steps.
- Any change to Lagrange's own platform contracts, which declare
  `resources: []`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1217` (vocabulary),
  `verification/FR-1218` (facts), `verification/FR-1219` (implicit
  facts), `verification/FR-1220` (wider creep), `verification/FR-1221`
  (coverage registry) and `verification/FR-1222` (checksum and fact
  table).

## Impact

- `gatehouse_openspec`:
  - `Gatehouse.OpenSpec.AshVerify.Vocabulary`, `Claims`, `Facts` and
    `Creep`, and the new `Gatehouse.OpenSpec.AshVerify.Implicit`,
    `Gatehouse.OpenSpec.AshVerify.Implicit.Ash`,
    `Gatehouse.OpenSpec.AshVerify.CoverageRegistry` and
    `Gatehouse.OpenSpec.AshVerify.EscapeHatches`;
  - `Gatehouse.OpenSpec.AshSync`, which takes its escape-hatch reading
    from `EscapeHatches`;
  - the `implicit:` and `coverage_registry:` keys of `ash_verify:`, and a
    `--base` flag of `mix gatehouse.openspec.ash_verify`;
  - `ash_state_machine` as a test-only dependency (0.2.13, already in the
    root lock);
  - the `lagrange` contract template.

## Consumers

- Axonn: `apps/axonn/test/mix/tasks/openspec_ash_verify_test.exs` tests
  the grader this change ports.
  - Cost: its sidecars change on the next sync (checksum line and
    tables). A modified or removed fact its contract does not declare is
    now exit 2. A fact kind its `.baseline.json` predates is reported
    under `scope_creep_vocabulary`, as today, not as creep.
  - Escape hatch: `implicit:` and `coverage_registry:` default to none,
    so nothing else changes.
- RESHER.
  - Cost: two modules (its tenancy, paper-trail and archival implicit
    facts; its `docs/coverage/registry.csv` reader), one `ash_verify:`
    block, root aliases for its old task names, and deleting the six
    files in Why.
  - Escape hatch: until it takes the pin, its own grader runs unchanged.
- Reelsberry.
  - Cost: none until it writes a `contract.yaml` with resources.
  - Escape hatch: not needed.
