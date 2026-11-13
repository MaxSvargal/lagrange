## Why

`openspec/specs/testing/spec.md` holds 199916 bytes in 157 requirements
(measured on `origin/main` 107a1e33c, 2026-11-13), over the 160000 cap of
`spec_cap:` in `.gatehouse.exs`, so `mix gatehouse.openspec.check` reports
`SpecBytes`. The capability holds four subjects under one name: how tests
are selected and linked to scenarios, how tests are made deterministic and
isolated, the kit a test is built from, and how gates run. Specs are
read-only to a lane, so only a change can move requirements.

## What Changes

- **Three new capabilities** receive 92 living requirements, each kept
  with its id (`testing/FR-NNN`), text and scenarios byte for byte:
  - `gate-runs` (31 requirements, 34383 bytes of blocks): how gates run,
    record a pass, hand back and share a machine.
  - `test-isolation` (25, 35161 bytes): a test waits on events, owns its
    processes and shares, and is quarantined when it flips.
  - `test-kit` (36, 49105 bytes): the kit's surface, case templates,
    fixtures, generated-app tests and the database case.
- **`testing` loses the same 92** through REMOVED entries that name the
  move. It falls from 199916 to about 81300 bytes. The three new specs
  start at about 34600, 35400 and 49400 bytes. All four are far under
  160000.
- **No citation changes.** The id is a namespace, not a directory:
  `openspec/specs/hosting-routing/` already holds `routing/FR-*` and
  `openspec/specs/hosting/` holds `sandbox/FR-*`. All 241 files that cite
  a moved id keep a valid citation, and a task proves no citation dangles.
- **Ten requirements stay in `testing` for now** because open changes
  modify them (design D3). A follow-up moves them once those archive.

## Non-Goals

- Renumbering or prefixing ids with the new capability name.
- Changing any requirement's text or any scenario.
- Moving the 26 gate requirements that `split-the-testing-capability`
  names, or `testing/FR-305`. That change is a separate, approved move
  into `gates`, and this change touches none of its ids (design D4).
- Editing any test, tag, baseline or lock digest.

## Capabilities

### New Capabilities

- `gate-runs`: gate runs, passes, hand-backs, hooks and machine slots.
- `test-isolation`: determinism, waits, process and share lifecycle,
  quarantine.
- `test-kit`: the test kit, case templates, fixtures and generated-app
  tests.

### Modified Capabilities

- `testing`: 92 requirements leave for the three above with their ids.

## Impact

- `openspec/specs/testing/spec.md` and three new
  `openspec/specs/<capability>/spec.md` files (at archive).
- No code and no test changes. 241 files cite the moved ids and are not
  edited; `openspec/specs/obligations.lock` keeps all its digests.
