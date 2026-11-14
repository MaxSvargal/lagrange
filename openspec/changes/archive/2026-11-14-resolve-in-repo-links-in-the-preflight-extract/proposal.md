## Why

On 2026-11-13 the loop watch on the loop host refused about 26 approved
changes with "fails openspec validate --strict". The preflight
(`coding-loop/FR-315`) validates in an extract of only the `openspec`
directory at the start commit. In this repository `openspec/schemas` is a
symlink (mode 120000) to `../packages/gatehouse_openspec/priv/openspec/schemas`,
so in the extract the link dangles and every change with
`schema: lagrange-minimal` fails with "unknown schema". The same change is
valid in a full checkout. The refusal text also starts with a newline after
the colon, so the watch's one-line log and status show an empty reason.

## What Changes

- The preflight extract holds, at the same ref, the target of every symlink
  under `openspec/` that points inside the repository (`coding-loop/FR-386`).
  A target outside the repository is never followed.
- A refusal from the validation names its first finding on its first line.

## Non-Goals

- Changing what `openspec validate` checks.
- Extracting the whole repository.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-386` (the extract resolves in-repository links).

## Impact

- lagrange_loop: `Lagrange.Loop.Preflight` builds the archive from the
  `openspec` tree plus link targets read from `git ls-tree -r`.
