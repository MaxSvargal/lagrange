## Why

Every new gate rule brings its own mechanism. `Gatehouse.Check` has 50
implementers, yet only 6 step definitions set `check:`, so `mix
gatehouse.step` cannot list per-finding rows for the 28 OpenSpec steps.
`mix gatehouse.run --json` rebuilds findings from printed text with three
regexes. Ceilings are parsed by ten private loaders and lowered by six
lowerers. Products then wrap the platform rather than configure it: RESHER
ships its own `Files`, `Readonly` and `Ceilings`. About 33 open changes each
add one more piece. This change gives the gates one check framework, so a
new rule is a small extension and not mechanism number nine.

The behaviour every rule implements is `Gatehouse.Check` at `packages/gatehouse/lib/gatehouse/check.ex:11`.

## What Changes

- **A check kernel** (`verification/FR-1280`). `Gatehouse.Check` gains
  metadata: id, group, default level, declared inputs, options schema,
  fixability and an explanation. It also gains a pure `run(ctx, opts)`. A
  registry of checks derives the gate steps, their read/write classes and
  the one OpenSpec check list. Today `Ops.Gates` lists those by hand in
  `@classes` and in two OpenSpec lists that already disagree on three checks.
  `findings/1` keeps working through a shim.
- **One finding shape** (`verification/FR-1281`). One `Gatehouse.Finding`
  shaped after SARIF 2.1.0: rule id, level, location, message, fingerprint,
  baseline state, suppressions and fix. Text, agent, JSON and SARIF output
  are all built from these structs. The `--json` regexes go.
- **One ledger** (`verification/FR-1282`..`FR-1284`). Exemptions with a
  reason, an owner and an end date. Shrink-only baselines keyed by rule,
  path and a fingerprint that does not depend on line numbers, with a count
  fallback. Metric ceilings. All three use one loader and one lowerer
  (`Gatehouse.Bookkeeping`), and a stale entry fails. CI may never create a
  row or grow one.
- **One run context** (`verification/FR-1285`). Each gate run computes the
  file index, the base and the changed files once. A pass is cached under a
  key built from the inputs the check declares. Checks that read across
  files key on the compile graph rather than on file contents.
- **Packs** (`verification/FR-1286`). Checks ship in a platform pack, in
  package packs and in product packs. A product configures checks through
  their options schemas, and adds checks of its own, but never wraps the
  gate.
- **Adapters** (`verification/FR-1287`). A legacy step adapter lands first
  and wraps every existing step unchanged. Credo and Boundary adapters map
  their output to findings. An ast-grep adapter is optional.
- **A test kit** (`verification/FR-1288`). `Gatehouse.CheckCase` takes
  valid, invalid and fixed fixtures. A meta-check requires that every
  registered check has at least one valid and one invalid case. A
  `nursery` group never blocks.
- **A guard against reinvention** (`verification/FR-1289`). A shrink-only
  ratchet counts the hand-rolled mechanisms: private ledger parsers,
  `defp wildcard`, direct `git ls-files` calls outside the run context,
  and steps without a check.
- **Migration in waves.** Each wave lands on its own and records its
  measured counts. Finding shapes go from 8 to 1, lowerers from 6 to 1,
  private loaders from 10 to 0. Gate wall time is recorded `MEASURED`
  before and after each wave.
- **Open changes.** This change absorbs four open changes, supersedes one
  and builds on the rest. `design.md` D10 lists each one and the wave that
  takes it.

## Amendment 2026-11-18 (rules and gates review)

The gates review (findings F2, F3, F14, F18 and F20) shows that a step's
scheduling, inputs, skip and level still live outside the step: in name-keyed
maps of `ops/lib/gates.ex` (`@classes`, `@slotted`, `@build_writers`,
`fan_out/1`), in two name-keyed baselines (`ops/baselines/step_inputs.tsv`,
`ops/baselines/memory.tsv`), in six overlapping input fields on
`Gatehouse.Step` and in four skip encodings. This amendment makes the check's
declaration the only place a step's properties live (design D13 to D18).

Added:

- **The declaration owns the step (`verification/FR-1315`).** Id, inputs,
  class, slot, `memory_mb`, `budget_s`, level, skip, ledger, fix and `needs`
  sit in the check's metadata. The registry derives the step. Ordering is
  explicit `needs` only, with no implicit "the step before me". Deleted:
  `@classes`, `@slotted`, `@build_writers`, `@off_the_chain`, `fan_out/1`,
  the name-keyed patches `fail_late_deprecations/1` and `all_scope/1` (they
  become per-rung `args`), and `ops/baselines/memory.tsv` as the per-step
  memory store (its rows become `memory_mb` declarations; measured peaks stay
  in the catch ledger). Closes F2.
- **One inputs declaration (`verification/FR-1316`).** `inputs:` with
  `content:`, `paths:`, `outside:` and `whole_tree:` replaces `paths:`,
  `scope:`, `plan:`, `reads:`, `tree:` and `inputs` on `Gatehouse.Step`. A
  `scope:` becomes a named input set. Deleted: `ops/baselines/step_inputs.tsv`
  and the `step_inputs:` table rule. It absorbs task 3.1 of
  `key-each-gate-step-on-its-own-inputs`: an undeclared step fails registry
  build instead of earning a baseline row. Closes F3.
- **Skips and levels with an owner and an end (`verification/FR-1317`).**
  `level: :block | :report` and `skip:` carry `owner:` and `until:` in the
  ledger row shape; an expired one fails. This replaces the level enum
  `:error | :warning | :note` of D1 for the gate's decision; a finding's
  SARIF level is derived from it (D15). Closes F18 for the kernel; making
  `skip:` and `level:` work for every preset is
  `run-lagrange-on-the-framework-preset`'s.
- **A derived command, strict flags and `--explain`
  (`verification/FR-1318`).** Closes F20 with the next bullet.
- **`mix gatehouse.run RUNG --plan` (`verification/FR-1319`).**
- **Ledgers and merge lines derived from declarations
  (`verification/FR-1320`).** `bookkeeping: kinds:`, `ratchets:`, `hints:`
  and the `.gitattributes` ledger lines come from the checks' ledger
  declarations; `mix gatehouse.githooks` writes a generated block; the
  `bookkeeping.attributes` check is deleted, as there is nothing left to keep
  in step. It absorbs the derived-files part of
  `tighten-ratchets-and-produce-derived-files` (the writers its
  `testing/FR-1037` runs come from the checks that declare a safe fix and a
  ledger, not a hand list). Closes F14.

Check options stay validated by each check's own schema (`verification/FR-1286`);
`declare-gatehouse-settings-in-one-schema` owns the settings loader and calls
that schema for every `checks:` key, so the kernel defines no second settings
validator.

New dependencies: `fold-the-gate-changes-and-enforce-the-stated-rules` (its
rule that a new `Gatehouse.Step` field, `GATEHOUSE_*` read or `ops/baselines`
file must come from a listed change guards this amendment's deletions while
the waves land) and `declare-gatehouse-settings-in-one-schema` (the one
settings loader the `checks:` options and the skip and level entries are read
through).

## Non-Goals

- Changing what any existing check finds. Each wave keeps the findings of
  every migrated check the same, row for row, against `main`. The only
  exception is findings that are stale today and fail from now on.
- A new runner or scheduler. `Gatehouse.Gates` keeps how steps are
  ordered, run side by side and slotted. Only where the step list comes
  from changes.
- Semgrep or CodeQL. Semgrep's Elixir support is Pro-only and CodeQL has
  none.
- A remote cache. Passes still come in through `mix gatehouse.passed.import`.
- Rewriting RESHER in this repository. RESHER's own change moves its
  `tools/gates` onto the packs once wave 4 lands. This change ships only the
  seams it needs.
- The flake ledger, the catch ledger and the verdict record. These are
  event histories, not exemptions, and they stay as they are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1280` to `verification/FR-1289`,
  and `verification/FR-1315` to `verification/FR-1320` (amendment).
  The check kernel, the finding, the ledger, the run context, packs,
  adapters, the test kit and the reinvention guard.

## Impact

- `packages/gatehouse/lib/gatehouse/check.ex`, `step.ex`, `gates.ex`,
  `bookkeeping*.ex`, `base.ex`, `changed_files.ex`, `touched.ex`,
  `source_cache.ex`, `glob.ex`, `preset.ex`, `steps.ex`, `text.ex`,
  `source_rules.ex` and `mix/tasks/gatehouse.run.ex` and `gatehouse.step.ex`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex` (`checks/0`) and
  the OpenSpec checks.
- `ops/lib/gates.ex` (`@classes`, `spec_check/3`), `ops/lib/checks.ex` and
  `ops/baselines/*`. The ten modules that parse their own ceilings.
- The `.gatehouse.exs` of each product. Every existing key keeps working.
  The new `checks:` key is optional.

## Consumers

- RESHER: `tools/gates/ceilings.ex`, `tools/gates/files.ex` and
  `tools/gates/readonly.ex` re-implement ceiling-raise detection, file
  selection and read-only paths. Its `precommit` and `prepush` are Mix
  alias lists wrapped as one opaque step.
- Lagrange's own `ops/lib/gates.ex` and `ops/lib/checks.ex`, the kernel's
  first user. Axonn's `ops/lib/gates.ex` through `gates: [preset: :product]`
  is the second product.

Cost: about six new modules, a few new callbacks on `Gatehouse.Check` with
defaults, new fields on `Gatehouse.Finding`, one ledger format next to the
current row syntax, and one `checks:` key in `.gatehouse.exs`.
Escape hatch: a product's existing Mix task, wrapped by the legacy adapter,
runs exactly as it does today. A check's `level:` can be set to `:off` with
a ledger reason. A product can still list raw `%Gatehouse.Step{}` entries
in `gates:`.
