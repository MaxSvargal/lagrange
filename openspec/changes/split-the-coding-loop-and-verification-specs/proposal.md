## Why

Two living specs are over the one readability cap, `spec_cap: 160_000` at
`./.gatehouse.exs:279` (`verification/FR-071`), so `mix gatehouse.openspec.bytes`
and every gate that runs it report them. Measured with `wc -c` on
`server/main` 1a8fabcc1 (2026-11-17):

| Spec | Bytes | Over the cap by |
|---|---|---|
| `coding-loop` (`openspec/specs/coding-loop/spec.md:7`, its requirements) | 164202 | 4202 |
| `verification` (`openspec/specs/verification/spec.md:7`, its requirements) | 180009 | 20009 |

The owner decided on 2026-11-05 that a spec over the cap is split by
subject and the cap is not raised (`split-the-testing-capability`, Why),
and `split-the-testing-spec-by-subject` (archived 2026-11-15) is the
method. Specs are read-only to a lane, so only a change can move
requirements. `bring-the-other-specs-under-their-bytes-ceilings` drafted a
`spec-process` group for `verification` on 2026-11-14, when it was 157980
bytes; that group alone (19250 bytes) now leaves `verification` at about
160800, still over the cap.

## What Changes

- **Four subjects leave for new capabilities**, each requirement kept with
  its id, text and scenarios byte for byte (the identity mapping of
  `split-the-testing-spec-by-subject` D1), so no citation, scenario tag,
  lock digest or baseline row changes. Block sizes are the bytes from a
  requirement's title line to the line before the next title:

| From | New capability | Subject | Requirements | Bytes |
|---|---|---|---|---|
| `coding-loop` | `staging-deploy` | the loop's staging deploy: release build, install, rollback and hold | FR-045, FR-046, FR-309, FR-320, FR-398 to FR-400 | 12190 |
| `coding-loop` | `skill-install` | installing the shipped skills and the loop's MCP entry for each agent | FR-128 to FR-131, FR-380, FR-383 | 13130 |
| `coding-loop` | `landing` | landing lanes: merge, gates, deps, push, removal and the lane table | FR-249, FR-251, FR-255 to FR-258, FR-266 | 9409 |
| `verification` | `spec-process` | what is checked about specs, ids, locks, changes, approvals, the archive and the roadmap | FR-058, FR-070 to FR-080, FR-994, FR-1011, FR-1012, FR-1031, FR-1069 to FR-1075, FR-1105, FR-1158 to FR-1160, FR-1177, FR-1178, FR-1187, FR-1188 | 46215 |

- **Eight ids wait for the open changes that modify them** and move in a
  one-id follow-up when that change archives, as in
  `split-the-testing-spec-by-subject` D3. Scan of
  `openspec/changes/*/specs/**` on 1a8fabcc1:

| Id | Open change that modifies it |
|---|---|
| `verification/FR-071` | `budget-the-ratchets-with-headroom`, `pay-down-the-ratchet-rows` |
| `verification/FR-079` | `count-a-gate-catch-once-per-fix` |
| `verification/FR-1031` | `renumber-approved-ids-through-a-proposed-contract` |
| `verification/FR-1011`, `verification/FR-1178` | `wait-less-on-dependency-chains` |
| `coding-loop/FR-249`, `coding-loop/FR-251` | `stabilize-the-loop-and-main-gate` |
| `coding-loop/FR-257` | `start-and-hand-back-a-lane-by-command` |

- **Sizes after the move**, with about 250 bytes of Purpose and header per
  new spec: with the eight waiting ids left in place, `coding-loop` about
  134300 and `verification` about 143000; after the follow-ups, about
  129500 and 133800. Each new spec starts under 50000.
- **`ops/scripts/check_split.exs` reads any source spec.** It now compares
  ADDED blocks with `openspec/specs/testing/spec.md` only and names the 26
  ids of `split-the-testing-capability`; it takes the source capability
  from each REMOVED entry's id namespace instead, so this change proves its
  move with the same script.
- **The `spec-process` row of `bring-the-other-specs-under-their-bytes-ceilings`
  is taken over here**, so the two changes never move the same id; that
  change keeps its five other specs. The owner chose this on 2026-11-17;
  that change is approved, so the drop is its SCR-001
  (`openspec/changes/bring-the-other-specs-under-their-bytes-ceilings/scr/001-its-verification-row-is-too-small-and-moves-elsewhere.md`).

## Non-Goals

- Raising `spec_cap:` or adding a per-spec row.
- Renumbering, rewording or re-wrapping any requirement or scenario.
- The other specs of `bring-the-other-specs-under-their-bytes-ceilings`
  (`accounts`, `engine`, `model-access`, `platform`, `web-shell`).
- Editing any test, tag, baseline or lock digest.
- Choosing other capability names: the owner accepted the four names and
  groups of the table as drafted on 2026-11-17 (relayed by the
  orchestrator; task 1.1).

## Capabilities

### New Capabilities

- `staging-deploy`, `skill-install`, `landing`, `spec-process`: the
  subjects of the table.

### Modified Capabilities

- `coding-loop`, `verification`: requirements leave with their ids.

## Impact

- `openspec/specs/coding-loop/spec.md`, `openspec/specs/verification/spec.md`
  and four new `openspec/specs/<capability>/spec.md` files (at archive).
- `ops/scripts/check_split.exs` (generalised, task 2.1).
- `bring-the-other-specs-under-their-bytes-ceilings`: its `verification`
  row is dropped by its SCR-001.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`:
  one sentence on where a requirement of a moved subject goes.
- No product code: ids, text and tags do not change.
