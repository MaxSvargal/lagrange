## Why

Lagrange holds the process checks around a contract: scenario links, the
obligation lock, a grader's location and its pending tag
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex:1`,
`obligation_lock.ex:1`, `contract_test_location.ex:1`, `pending_graders.ex:1`).
It runs graders per app in `ops/lib/lanes.ex:400`. It does not grade a
contract's `resources:` against the product's DSL. Lagrange's own contracts
declare `resources: []`.

Two products wrote that grader:

- axonn: `apps/axonn/dev/mix_tasks/openspec.ash.verify.ex`, 1,661 lines, and
  `openspec.ash.sync.ex`, 689 lines. It covers `module`, `domain`,
  `operation`, `multitenancy`, `attributes`, `identities`, `actions` and
  `policies`, with exit codes 0 to 3 (lines 10 to 18).
- RESHER: `tools/gates/contract.ex` (572 lines), `contract_verify.ex` (666),
  `ash_model.ex` (432), `ash_sync.ex` (200) and the tasks
  `resher.contract.verify` (232) and `openspec.ash.sync` (157). It uses the
  same exit codes. It adds product keys (`paper_trail`, `archival`), a
  precommit mode where remaining work passes, and a creep baseline read from
  the base branch's derived snapshot.

`keep-one-copy-of-the-tooling` already moves axonn's tasks into
`gatehouse_openspec`. This change adds only what a second product needs
from the moved grader.

Depends on: `keep-one-copy-of-the-tooling`.

## What Changes

- The moved grader takes product keys. Each key names the DSL section that
  holds it, and one generic Spark reader grades them all. A key that no
  setting names still exits 3.
- With no `.baseline.json`, creep is graded against the derived snapshot at
  the base ref. This lets a gate grade creep, not only a runner.
- A gate mode passes exit 1 (remaining work) and still blocks exits 2 and 3.
  `precommit` runs this mode, and `prepush` runs the strict one.
- A product's own process rules, such as a punctuation ban or restricted
  paths, stay `source_rules:` modules. Nothing new is needed for them.
- A product's fault-injection records move to the
  `Gatehouse.OpenSpec.MutationRecorder` format (`mutation_recorder.ex:5`).
  No new requirement is needed for this.

## Non-Goals

- Moving axonn's tasks. `keep-one-copy-of-the-tooling` owns that.
- A grader with no Ash dependency. The grader stays in `gatehouse_openspec`,
  as that change's design says (line 51).
- A per-key grader module, and a `snapshot:` path setting (design.md,
  Deferred).
- Grading a product's coverage registry. It stays a product step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-991` (product keys),
  `verification/FR-992` (creep against the base snapshot) and
  `verification/FR-993` (gate mode).

## Impact

- `packages/gatehouse_openspec`: the moved verify task gains a `keys:`
  setting, a base-ref fallback and `--allow-remaining`.
- Products: the second product deletes its copy of the grader once it
  runs on Lagrange (see Why). axonn sees no behaviour change.

## Consumers

- axonn: `apps/axonn/dev/mix_tasks/openspec.ash.verify.ex`, which moves into
  the package and keeps its vocabulary.
- RESHER: `tools/mix/tasks/resher.contract.verify.ex` and
  `tools/gates/contract_verify.ex`, replaced by the package task with
  `keys: [paper_trail: [:paper_trail], archival: [:archive]]`. Its derived
  snapshot moves to the `contract.md` sidecars of `verification/FR-074`.

Cost: one setting, one fallback and one flag on a task that is being moved
anyway; for RESHER, also one move of its per-domain snapshot to the
sidecars. Escape hatch: a product that sets no `keys:` and passes no flag gets
axonn's behaviour unchanged.
