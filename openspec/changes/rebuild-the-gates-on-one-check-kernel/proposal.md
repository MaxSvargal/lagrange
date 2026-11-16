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

- `verification`: adds `verification/FR-1280` to `verification/FR-1289`.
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
