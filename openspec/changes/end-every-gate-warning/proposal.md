## Why

Eight gate steps end `warned` on `main` whatever the diff touches, and
a warning nobody acts on is noise that hides the one that matters.
MEASURED 2026-11-09 on `origin/main` (`a1962e3d8`) with `mix
gatehouse.run precommit --all --json`, `mix gatehouse.step layers` and
`mix openspec.check`:

- `source_rules`: 12 test-hygiene rows over their `test.ceiling`, 31
  hits over; `packages/gatehouse`, `lagrange_loop` and `lagrange_host`
  have no `test.ceiling` at all.
- `prompt_names`: 1, `mix host.person` in the `loop_host` role's
  read-back message, a task no package ships yet.
- `layers`: 17 compile-connected edges over
  `ops/baselines/compile_connected.tsv` (engine 109 > 99, loop 6 > 0,
  host 1 > 0).
- `package_surface`: 617 lines in 23 packages; 497 "no other package
  names it", 92 not in `surface.baseline` (67 dead, 21 test-only, 4
  data).
- `deprecations`: 3 delegates in `lagrange_hosting` with no removal
  date.
- `registries`: 56 computed keys "not checked" (queues 3, config 53).
- `rule_tests`: 10 test files not in `ops/baselines/rule_tests.tsv`.
- `openspec.check`: `spec bytes` (the testing spec at 178,672 bytes
  against 160,000), `person files` (64 findings in 33 changes) and `scr
  status` (1).

Four of them have an open change that would end the warning; none has a
date. The gate list meanwhile grows: 71 distinct steps and checks today
(31 in `precommit`, 9 more in `prepush`, 30 in `openspec.check`, 1
live).

The owner decided on 2026-11-09 in chat: no new gate step lands until
every step that warns today is an error or deleted, except one that
replaces a deleted step or answers a red run on the server that
`precommit` missed.

## What Changes

- **A step freeze (`verification/FR-1175`).** While this change is
  open, a diff that adds a gate step without removing one, or without
  citing a server incident in its change's `gate_incident:` field, is
  refused by `precommit`'s `tree_guards` step and by `openspec.check`.
  Archiving this change ends the freeze.
- **A warning has an owner and an end (`verification/FR-1176`).** A
  step that can end `warned` names the change that ends the warning and
  a date. Past the date, or with neither, `prepush` and
  `openspec.check` end it failed; `precommit` keeps warning, with the
  change and the date.
- **Each warning today gets its verdict** (design D3): paid now
  (`source_rules`, `layers`, `deprecations`, the surface rows, `person
  files`, `scr status`), made an error after its owner change
  (`prompt_names`, `rule_tests`, `spec bytes`, new surface rows), or
  deleted (the `registries` computed-key line, once the owner says
  yes; the surface "no other package names it" line).
- **Person steps** (the SCR decision, the `prompt_names` allow entry,
  the `registries` deletion) go through the queue of
  `queue-every-persons-decision-in-one-place`, as files under
  `person/`.

## Non-Goals

- Merging the duplicate step pairs of design D5. They are listed for
  `run-fewer-quieter-gates-within-a-budget`, whose step budget takes
  over once the freeze ends.
- Changing how a ceiling counts; `budget-the-ratchets-with-headroom`
  and `give-every-ratchet-an-owner-and-an-end` own that.
- The `source_rules` crash under `--all` (design, Context): a red step,
  not a warning; another lane fixes it.

## Metric

- Steps that end `warned` on `main` with `--all`: 8 today; target 0.
- Distinct gate steps and checks: 71 today; target no growth while the
  freeze holds.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1175` and `FR-1176`.
- `testing`: modifies `testing/FR-059` and `testing/FR-085`, which
  said a ceiling and `rule_tests` never fail a gate. `precommit` still
  only reports; `prepush` and `openspec.check` end the report by
  `verification/FR-1176` (design D6). `platform/FR-213` already says
  its step fails and stays as it is.

## Impact

- `packages/gatehouse`: `Gatehouse.Step` (`warns:`), `Gatehouse.Gates`
  (the end), `Gatehouse.Registries`, `Gatehouse.PackageSurface`,
  `Gatehouse.Tests.RuleTests`, `mix gatehouse.brief`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Metadata`
  (`gate_incident:`).
- `ops`: `ops/lib/gates.ex`, `ops/baselines/gate_steps.tsv`, a guard
  under `ops/test/gates/`.
- The packages the paid rows sit in: `lagrange_engine`,
  `lagrange_loop`, `lagrange_host`, `lagrange_hosting`,
  `lagrange_billing`, `lagrange_model_access`, `lagrange_storage` and
  `gatehouse`.

## Consumers

- Axonn calls `Lagrange.Hosting.Publish.MigrationClassifier`; its
  removal date gives it a month. Cost: one alias. Escape hatch: the
  delegate stays until the date.
- Reelsberry and RESHER: a product's own steps are untouched; a product
  that declares no `warns:` keeps today's behaviour until it sets one.
