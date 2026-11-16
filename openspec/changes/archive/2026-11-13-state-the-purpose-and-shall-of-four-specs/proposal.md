## Why

`openspec validate --all --strict` fails 4 of 266 items on `main` and on
every branch cut from it: `spec/engine`, `spec/testing` and `spec/web-shell`
because their `## Purpose` still reads "TBD - created by archiving change
...", and `spec/model-access` because three requirements carry no `SHALL`
or `MUST` (`015-FR-005`, `model-access/FR-005`, `model-access/FR-006`).
Strict mode treats each warning as a failure, so the validation step of
every change reports red for a reason no change causes.

A delta cannot carry a Purpose: the validator reads a delta's `## Purpose`
only when the capability is created. A Purpose is therefore replaced in an
archive commit, as `split-the-testing-capability` design D6 does for
`gates`. The three requirement texts are modified through a delta.

## What Changes

- **`model-access`**: three requirements are modified so that each states
  its rule with `SHALL`. Only the opening sentence of each changes, and no
  scenario does. Ids are unchanged.
- **`engine`, `testing`, `web-shell`**: at archive, the `## Purpose` of each
  is replaced by one sentence naming what the capability is for (design D1).

## Non-Goals

- Moving or renumbering any requirement.
- Reducing the size of `testing` (`bring-testing-under-the-spec-cap`).
- Changing any rule's meaning: `SHALL` is added to sentences that already
  state the rule.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: `015-FR-005`, `model-access/FR-005` and
  `model-access/FR-006` state their rule with `SHALL`.

## Impact

- `openspec/specs/model-access/spec.md` and the `## Purpose` of
  `openspec/specs/engine/spec.md`, `openspec/specs/testing/spec.md` and
  `openspec/specs/web-shell/spec.md`, all at archive.
- `openspec/specs/obligations.lock`: three digests change (`mix
  gatehouse.openspec.lock --write` in the archive commit).

## Consumers

None. No product cites a Purpose, and the three requirements keep their
ids and scenarios.
