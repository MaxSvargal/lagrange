## Why

Two reviews of `server/main` at `56e74905a` (the rules side and the gate
machinery) found that Lagrange states rules its own configuration never
turns on, and that its open gate changes each add a mechanism and none
removes one.

- **Rules stated as enforced but off in Lagrange.** Principle X names
  `openspec: [tick_requires:]` as the mechanism for the fault-injection
  lines, but the default is `[]` (`packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:38`)
  and Lagrange's `.gatehouse.exs` sets none, so `task_ledger` never asks
  for the lines. Lagrange's `.gatehouse.exs` has no `readonly:` key, so the
  `readonly` step (`packages/gatehouse/lib/gatehouse/readonly.ex`, "With no
  `readonly:` the step finds nothing") and the plugin's `protected-paths.sh`
  (`verification/FR-1209`) are no-ops in the platform's own repository.
  The contract guard `contract-guard.sh` (`testing/FR-1035`) is registered
  in the repository's `.claude/settings.json`, not in the plugin's
  `hooks.json`, so no product gets it.
- **Mechanism sprawl.** About 45 open changes touch the gate machinery and
  more than 20 are approved with no task ticked. Recent landings added step
  fields (`reads:`, `tree:`), environment switches
  (`GATEHOUSE_GATE_SLOT_GIB`) and baselines (`ops/baselines/step_inputs.tsv`,
  `root_walks.tsv` on 2026-11-17). Three changes define a product preset,
  six touch seats and queues, five touch ratchets.

## What Changes

- **The fold (process, lands with this draft).** The open gate changes are
  folded into one ordered list of owners (design.md, D1). Each superseded
  change carries a `> Superseded 2026-11-18 by ...` note in its proposal
  and keeps its evidence; one with no ticked task returns to `draft`, one
  with ticked work gains its owner in `depends_on`. No change is deleted.
- **Lagrange turns on what its rules state (`verification/FR-1337`).**
  `.gatehouse.exs` sets `readonly:` for `openspec/specs/**`,
  `openspec/changes/*/contract.yaml`, `openspec/principles.md` and the
  packaged principles template, and `openspec: [tick_requires:
  ["Fault-injection:", "Caught-by:"]]`. The plugin's `hooks.json`
  registers the contract guard on `Write|Edit|MultiEdit|NotebookEdit`, and
  the repository's `.claude/settings.json` drops its own copy.
- **No new gate mechanism outside its owner (`verification/FR-1338`).** A
  framework step `mechanism_freeze` fails a diff that adds a
  `Gatehouse.Step` struct field, a new `GATEHOUSE_*` or `LAGRANGE_*`
  environment read in package or `ops` code, or a new file under
  `ops/baselines/`, unless the diff belongs to one of the owner changes the
  step lists. The list shrinks as each owner archives.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1337` (the platform configures
  the mechanisms its rules name) and `verification/FR-1338` (the mechanism
  freeze).

## Non-Goals

- No rule registry, no new guard and no settings schema: those are the
  owners this change lists (`declare-every-rule-in-one-registry`,
  `guard-an-agents-writes-from-the-readonly-setting`,
  `declare-gatehouse-settings-in-one-schema`).
- No change to the principles text. Principle X names
  `openspec/principles.md`, which is a product's path; Lagrange's binding
  file is the packaged template, which `openspec/config.yaml` already names.
  The `readonly:` list names both.
- No retirement of `contract-guard.sh` or `protected-paths.sh`; the one
  write guard of `guard-an-agents-writes-from-the-readonly-setting`
  replaces both later.
- No product configuration. RESHER and other products are untouched.

## Depends on

Nothing. Every owner change in the freeze list depends on this one, so the
freeze is in place before they start.

## Impact

- `.gatehouse.exs` (`readonly:`, `openspec: [tick_requires:]`).
- `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json` and
  `.claude/settings.json`; the test of `testing/FR-1035` reads the plugin
  file.
- `ops/lib/gates.ex` and a new `ops/lib/mechanism_freeze.ex` with its test.
- Lanes that tick a behaviour task without the two lines now fail
  `task_ledger` in Lagrange, as the principles already say they should.
