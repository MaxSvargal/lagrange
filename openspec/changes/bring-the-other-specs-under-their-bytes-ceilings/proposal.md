## Why

`openspec/specs/bytes.ceiling` holds one row per living spec, and
`mix gatehouse.openspec.bytes` reports a spec over its row. On `main`
only `testing` is over (160060 against 160000), and
`split-the-testing-capability` is the approved answer for it. A trial
archive of the 21 changes whose tasks are done (`ops/scripts/archive-
ready.sh`, 2026-11-06) leaves six more specs over their rows, and the new
`coding-loop` spec with no row at all:

| Spec | Bytes after the trial | Row | Over by |
|---|---|---|---|
| `accounts` | 101096 | 89000 | 12096 |
| `engine` | 68559 | 54000 | 14559 |
| `model-access` | 100571 | 95000 | 5571 |
| `platform` | 128683 | 121000 | 7683 |
| `verification` | 113153 | 105000 | 8153 |
| `web-shell` | 17257 | 14000 | 3257 |
| `testing` | 169532 | 160000 | 9532 |

The owner decided on 2026-11-05 that a spec over its row is split by
subject and its row is not raised (`split-the-testing-capability`,
Why). The same decision applies to the six, and doing it spec by spec in
the order each one is crossed repeats the work of that change six times.
Open changes keep touching them: 1 on `accounts`, 10 on `engine`, 3 on
`model-access`, 19 on `platform`, 29 on `verification` and 5 on
`web-shell` as of 2026-11-06.

## What Changes

- **Each of the six gives a subject to a new capability**, by the rule
  and with the script of `split-the-testing-capability` (its D1, D2 and
  D4): every moved requirement keeps its id, its text and its scenarios
  byte for byte, so no citation, tag, lock digest or baseline row
  changes. Candidates, measured on the trial archive:

| From | New capability | Subject | Requirements | Bytes | Leaves |
|---|---|---|---|---|---|
| `accounts` | `messaging` | mail the platform sends and what a person chooses to be told, over mail and chat | FR-006 to FR-009, FR-011, FR-012, FR-031, FR-032, FR-035, FR-036, FR-040 to FR-046, FR-048 | 29077 | 72019 |
| `engine` | `flows` | what a flow declares and a run records for a person, a subject and a deadline | FR-552 to FR-555, FR-557, FR-558, FR-561 to FR-563, FR-570, FR-571, FR-573 | 14091 | 54468 |
| `engine` | `artifacts` | artifact types, their keys and reuse | FR-399, FR-401, FR-402, FR-404, FR-405 | 8726 | 45742 |
| `model-access` | `media-access` | media providers, jobs and their cost | FR-036, FR-045 to FR-049, FR-055, FR-056 | 10887 | 89684 |
| `platform` | `upgrades` | the release set, pin bumps, the starter and the notice an upgrade gives | FR-015, FR-037, FR-065, FR-074 to FR-076, FR-079, FR-080, FR-090, FR-100, FR-101 | 16003 | 112680 |
| `verification` | `spec-process` | what is checked about the specs, locks, archive and roadmap | FR-058, FR-070 to FR-080, FR-1011, FR-1012 | 18551 | 94602 |
| `web-shell` | `screens` | declared screens | FR-410, FR-413 to FR-417 | 4514 | 12743 |

- **A new requirement goes where its subject lives.** One sentence in
  `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-
  orchestrator/references/lanes.md`, beside the one that
  `split-the-testing-capability` task 2.2 adds, tells a spec lane to
  write a requirement of a moved subject under the new capability, with
  an id from `mix gatehouse.openspec.id_next <capability>`.
- **Every new capability gets its row**, at its size rounded up, and
  each source row is lowered by `mix gatehouse.openspec.bytes --write`.
  `coding-loop`, which the archive of `install-the-skills-into-claude-
  code-and-cursor` creates, gets one too.
- **The superseded draft is retired.** `split-the-gates-out-of-the-
  testing-capability` asks the person to choose between splitting and
  raising the row, a choice the owner has made; the second draft of the
  same split adds nothing to `split-the-testing-capability`.

## Non-Goals

- `testing` and the `gates` capability: `split-the-testing-capability`
  owns them, and this change touches neither delta nor script.
- Renumbering, rewording, or a new ceiling number for any spec.
- Choosing the subjects for good. The table is the proposal; the owner
  confirms the names in task 1.1 before any delta is written, since a
  capability name is read by every product that cites an id.

## Capabilities

### New Capabilities

- `messaging`, `flows`, `artifacts`, `media-access`, `upgrades`,
  `spec-process` and `screens`: the subjects of the table.

### Modified Capabilities

- `accounts`, `engine`, `model-access`, `platform`, `verification`,
  `web-shell`: requirements leave with their ids.

## Impact

- The six living specs, seven new ones and `openspec/specs/bytes.ceiling`
  (at archive); `lanes.md`; and the `specs/<capability>/` deltas of the
  open changes that add to a moved subject (design D3).
- No code and no test: ids, text and tags do not change.
