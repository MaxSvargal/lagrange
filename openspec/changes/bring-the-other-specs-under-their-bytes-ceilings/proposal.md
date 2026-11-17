## Why

Living specs have one readability cap, `spec_cap: 160_000` in
`.gatehouse.exs` (`verification/FR-071`, owner decision 1). The per-spec
rows of `openspec/specs/bytes.ceiling` that this change was drafted
against are gone (commit `cfccdbbbf`), and `mix gatehouse.openspec.bytes`
now reports a spec over the cap. The sizes below were re-measured on this
tree (`0d7a4bad5`, 2026-11-14), replacing the 2026-11-06 trial archive.

On this tree only `testing` is over the cap, and
`split-the-testing-capability` is the approved answer for it. The six
specs this change drafted a split for are under the cap:

| Spec | Bytes now | Headroom under 160000 |
|---|---|---|
| `accounts` | 101768 | 58232 |
| `engine` | 72754 | 87246 |
| `model-access` | 101353 | 58647 |
| `platform` | 139834 | 20166 |
| `verification` | 157980 | 2020 |
| `web-shell` | 17275 | 142725 |
| `testing` | 199913 | over by 39913 (not this change's) |
| `coding-loop` | 103729 | 56271 |

Since 2026-11-17 (SCR-001) `verification` is split by `split-the-coding-loop-and-verification-specs`.

Only `verification` is close: 2020 bytes of headroom, and 58 open changes
add to it (127 open change-spec pairs touch the six specs on this tree,
against 67 on 2026-11-06). The owner decided on 2026-11-05 that a spec
over its limit is split by subject and the limit is not raised
(`split-the-testing-capability`, Why). This change applies the same
subject split to the six before they cross the cap, so the splitting is
done once and not six times in the order each is crossed. Task 1.1 asks
the owner whether to do it now, for `verification` and `platform` only,
or not at all.

## What Changes

- **Each of the six gives a subject to a new capability**, by the rule
  and with the script of `split-the-testing-capability` (its D1, D2 and
  D4): every moved requirement keeps its id, its text and its scenarios
  byte for byte, so no citation, tag, lock digest or baseline row
  changes. Candidates, measured on this tree:

| From | New capability | Subject | Requirements | Bytes | Leaves |
|---|---|---|---|---|---|
| `accounts` | `messaging` | mail the platform sends and what a person chooses to be told, over mail and chat | FR-006 to FR-009, FR-011, FR-012, FR-031, FR-032, FR-035, FR-036, FR-040 to FR-046, FR-048 | 29173 | 72595 |
| `engine` | `flows` | what a flow declares and a run records for a person, a subject and a deadline | FR-552 to FR-555, FR-557, FR-558, FR-561 to FR-563, FR-570, FR-571, FR-573 | 14204 | 58550 |
| `engine` | `artifacts` | artifact types, their keys and reuse | FR-399, FR-401, FR-402, FR-404, FR-405 | 8726 | 63913 (49824 with `flows`) |
| `model-access` | `media-access` | media providers, jobs and their cost | FR-036, FR-045 to FR-049, FR-055, FR-056 | 10887 | 90466 |
| `platform` | `upgrades` | the release set, pin bumps, the starter and the notice an upgrade gives | FR-015, FR-037, FR-065, FR-074 to FR-076, FR-079, FR-080, FR-090, FR-100, FR-101 | 16628 | 123206 |
| `web-shell` | `screens` | declared screens | FR-410, FR-425 to FR-429 | 4514 | 12761 |

  The `web-shell` ids differ from the 2026-11-06 draft, which listed
  `FR-413` to `FR-417`. Those ids now belong to
  `keep-only-shared-utilities-in-the-web-kit`; the declared-screens requirements
  hold `FR-425` to `FR-429`, and the 4514 bytes are unchanged.

- **A new requirement goes where its subject lives.** One sentence in
  `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-
  orchestrator/references/lanes.md`, beside the one that
  `split-the-testing-capability` task 2.2 adds, tells a spec lane to
  write a requirement of a moved subject under the new capability, with
  an id from `mix gatehouse.openspec.id_next <capability>`.
- **No per-spec rows are written.** The single `spec_cap` covers every
  new capability, so the archive adds no `bytes.ceiling` row.

## Ordering

This change is ordered after `keep-only-shared-utilities-in-the-web-kit`. Both touch
`web-shell`: that change adds `web-shell/FR-413` to `FR-415` and `FR-418`
(and a second draft change adds `FR-416` and `FR-417`), and this change
moves `FR-410` and `FR-425` to `FR-429` out. The ids do not collide, but
both edit `specs/web-shell/` and the move script's `--check` must read the
spec after the wording requirements have landed. Do not start task 2.1
before that change has archived.

## Non-Goals

- `testing` and the `gates` capability: `split-the-testing-capability`
  owns them, and this change touches neither delta nor script.
- Renumbering, rewording, or a new cap number for any spec.
- Choosing the subjects for good. The table is the proposal; the owner
  confirms the names in task 1.1 before any delta is written, since a
  capability name is read by every product that cites an id.
- `verification`: moved by `split-the-coding-loop-and-verification-specs`,
  which owns the `spec-process` capability.

## Capabilities

### New Capabilities

- `messaging`, `flows`, `artifacts`, `media-access`, `upgrades` and
  `screens`: the subjects of the table.

### Modified Capabilities

- `accounts`, `engine`, `model-access`, `platform`, `web-shell`:
  requirements leave with their ids.

## Impact

- The five living specs and six new ones (at archive); `lanes.md`; and
  the `specs/<capability>/` deltas of the open changes that add to a
  moved subject (design D3).
- No code and no test: ids, text and tags do not change.
