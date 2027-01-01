## Why

A lane writes code, runs one check without tests and the tests of its own tasks, and leaves everything else to the landing train (owner, 2026-12-31). No command does that. Each lane types its own `mix compile`, `mix format` and `mix credo` with a list of files, and nobody types the product's own static steps, so the train meets findings of `credo`, `source_rules` and the migrations check about an hour later. `mix gatehouse.handback --cheap` (`gates/FR-082`, `packages/gatehouse/lib/gatehouse/handback.ex:253`) is no answer: it needs committed work, fetches and merges the base, builds the merged tree and judges all of it.

## What Changes

- **`gates/FR-2003`**: `mix gatehouse.handback --quick` checks the lane's own tree over the files it changed: compile with warnings as errors, format, Credo, and the static steps `handback: [quick: [STEP]]` names. It prints one line per finding with its file and line. A check that could not run is `not checked`, exit 75, and never a pass.
- `--tests` adds one run of the test files the lane's newly ticked tasks name after `Verify`.

## Non-Goals

- A verdict. `mix gatehouse.lane.push` goes on reading the precommit and the `--cheap` verdict of the head.
- Steps that need a database or a suite. The command names the precommit steps it left to the train.
- The base's own findings in files the lane did not change. They are named and do not fail the command.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-2003`.

## Impact

- `gatehouse`: `packages/gatehouse/lib/gatehouse/handback/quick.ex`, `packages/gatehouse/lib/gatehouse/handback.ex`, `packages/gatehouse/lib/mix/tasks/gatehouse.static.ex`, `packages/gatehouse/lib/gatehouse/config/section.ex` and `packages/gatehouse/priv/mix/gate_slot.exs`.
- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_tests.ex` and the skill `lagrange-lane-protocol`.

## Consumers

- Every product on `gatehouse`, with no change of its own: without `handback: [quick:]` the command runs `source_rules`, `text`, `migrations.check` and `lagrange.migrations.check`, those of them the product's gates declare.
  Cost: a product that wants its own lints there lists their step names once.
  Escape hatch: `handback: [quick: []]` leaves compile, format and Credo.
- This repository names its steps with the patch `person/001-name-the-quick-steps.patch`, which a person applies.

## Metric

| Item | Baseline (MEASURED 2026-12-31) | Target |
|---|---|---|
| Commands a lane types for its closing check without tests | 3 | 1 |
| Static steps of the product in that check | 0 | each step the product names |
