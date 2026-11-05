## Why

The `lagrange` schema and its contract template told an agent to run
`mix openspec.ash.verify` and promised exit codes 1, 2 and 3
(`packages/gatehouse_openspec/priv/openspec/schemas/lagrange/schema.yaml:5`,
`templates/contract.yaml:3`). No Lagrange code has that task. It lives
only in Axonn, at `apps/axonn/dev/mix_tasks/openspec.ash.verify.ex`
(1,661 lines), with a solo task beside its test container. On 2026-11-05 the
owner asked for it to come out of Axonn.

This is the `openspec.ash.verify` slice of `keep-one-copy-of-the-tooling`
task 2.1. It ships alone so the template's promise holds now.
`grade-a-products-process-in-gatehouse-openspec` builds on this move.

## What Changes

- `gatehouse_openspec` ships `mix gatehouse.openspec.ash_verify`, with
  Axonn's flags, vocabulary, JSON keys and exit codes 0 to 3. It takes the
  package prefix, as every package task does
  (`move-the-openspec-process-tasks-into-gatehouse-openspec` design D2); a
  product that wants the old name keeps a root alias.
- Anything that named Axonn becomes a setting under
  `openspec: [ash_verify: [domains:, app:, capabilities:, solo_task:, parallel:]]`.
  With nothing set, the task reads the `ash_codegen:` projects' domains and
  runs in the root.
- A product may supply capability probes. The package's own read no
  environment variable. A `requires:` name that no probe answers for is
  exit 3, listed under `unknown_capabilities`.
- The solo re-run protocol is `Gatehouse.OpenSpec.AshVerify.Solo`. A
  product's solo task only starts and stops what its children share.
- The template and schema text now matches what the task grades:
  - `policies` and `default` are graded;
  - nothing flags escape hatches or reads `opaque`;
  - capability names come from probes.

## Non-Goals

- Deleting Axonn's copy. Axonn does that through its pin (tasks.md, 4).
- `openspec.ash.sync`, `verify.change` and the rest of the group, which
  stay in `keep-one-copy-of-the-tooling` task 2.1.
- Product keys, a base-ref baseline and a gate mode. Those belong to
  `grade-a-products-process-in-gatehouse-openspec`.
- Grading Lagrange's own platform contracts. Their scenarios point at
  package tests outside the change, so the task reports them ungradeable
  (design.md, D5).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1069` (settings),
  `verification/FR-1070` (exit grade), `verification/FR-1071`
  (capabilities) and `verification/FR-1072` (scenario runs).

## Impact

- `gatehouse_openspec`:
  - the task `gatehouse.openspec.ash_verify`;
  - the module `Gatehouse.OpenSpec.AshVerify` and its parts;
  - the `ash_verify:` key of `openspec:`;
  - Ash as a test-only dependency;
  - template and schema text.
- `lagrange_test_kit`: a test for `LagrangeTestKit.ScenarioReport`, the
  formatter the task reads. Its code is unchanged.

## Consumers

- Axonn.
  - Cost: it deletes its 1,661-line task and its tests, cuts its solo task
    down to a wrapper around `Solo.run/3`, and adds one `ash_verify:`
    block. The JSON gains `unknown_capabilities`.
  - Escape hatch: its runner, hooks and `openspec.archive.ready` call the
    task by name with the same flags. None of them changes.
- Reelsberry and RESHER.
  - Cost: none until they write a `contract.yaml`. They get the task
    through their pin.
  - Escape hatch: not needed.
