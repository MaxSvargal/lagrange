> Superseded 2026-11-15 by `rebuild-the-gates-on-one-check-kernel`: its catalogue, seams and ceilings files would be a third ledger, and FR-1256 and FR-1257 clash with `count-ash-builder-calls-in-the-package-surface`. Returned to draft; its intent moves into the kernel packs (wave 4).

## Why

A product that wants one way to do each recurring thing (reach a record, act without a person, read the clock, refuse an action) ends up with the same three parts per way: a rule that finds the other ways, a list of the files that may still use them, and a number that says how long the list may be. Today each part lives somewhere different. `source_rules:` names the rule modules, the seams file maps a rule to its permitted files (`Gatehouse.SourceRules.seam/2`), and a `*.ceiling` row holds the count. Nothing ties the three together, so a standard can lose its rule, keep a stale seam, or have a ceiling nobody lowers, and no step notices.

The first consumer, RESHER, measured the cost on 2026-11-14: 32 standards, 14 held by a source rule, 12 by an Ash verifier, 3 by a test and 3 by a platform check, with the catalogue only in prose. A second product would copy the shape and the gap with it.

## What Changes

- A `standards:` section in `.gatehouse.exs` names a catalogue file, a seams file and a ceilings file. The catalogue is a list of rows; a row has a `code`, a `kind` (the product's own grouping), a `gate` (a source rule name, an Ash verifier module, a test path or a platform step name), a `ceiling` and a `doc` anchor.
- The `source_rules` step checks the catalogue: a row without a resolvable gate, a ceiling or a doc anchor, and a repeated code, are findings that name the row.
- Each row's seam count is a keyed row in the standards ceilings file, ratcheted down by `Gatehouse.Bookkeeping`. A seam list longer than its row fails; `--write` only lowers it.
- A source-rule finding for a catalogued rule names the standard's `code` and `doc` anchor next to the rule name, so the person sees which standard they broke and where it is explained.
- A seam whose pattern no longer matches stays what `testing/FR-053/S8` already makes it: reported with "drop it". This change reuses that and adds no second report.

## Non-Goals

- Choosing the standards. A product writes its own catalogue; the platform ships none.
- A new gate step. The check runs inside the existing `source_rules` step, which already loads the rule modules and the seams file.
- Raising a ceiling. Only `Ratchet-Raise:` raises one, as for every ratchet.
- Writing the product's verifiers or tests. A row only names them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1255` (a catalogue row is whole), `verification/FR-1256` (seams are counted by a ratcheted row) and `verification/FR-1257` (a finding names its standard).

## Impact

- `packages/gatehouse`: `Gatehouse.Standards` (read the catalogue, resolve a gate, count seams); a call from `Gatehouse.SourceRules.run/1`; the `standards:` setting; `Gatehouse.Bookkeeping` gets no change, the ceilings file is a `keyed` file under `ratchets:`.
- Products: a product with no `standards:` section sees no change.

## Consumers

- RESHER: `docs/agents/conventions.md` holds the product's standards as prose with no rule, seam list or ceiling tied to them; it moves to a catalogue file the step checks.
- Axonn: `.gatehouse.exs` names `source_rules:` and `seams:` for its own rules; a catalogue row per rule ties each to a doc anchor and a ceiling.

Cost: one setting, one module, one call in an existing step.
Escape hatch: a product without `standards:` runs its rules, seams and ceilings as it does today.
