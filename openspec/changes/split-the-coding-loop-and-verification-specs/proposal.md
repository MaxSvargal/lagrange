## Why

Living specs have one readability cap, `spec_cap: 160_000` in
`.gatehouse.exs`, read at `packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex:3` (`verification/FR-071`). Two specs are far over it, so
`mix gatehouse.openspec.bytes` reports them on every check and every
OpenSpec step re-reads them. Measured with `wc -c` on `server/main`
223de52c0 (2026-11-17):

| Spec | Bytes | Over the cap by | Requirements |
|---|---|---|---|
| `coding-loop` (`openspec/specs/coding-loop/spec.md`) | 189263 | 29263 | 108 |
| `verification` (`openspec/specs/verification/spec.md`) | 189193 | 29193 | 143 |

`deployment` (164138 bytes) is the third spec over the cap; it is split by
`split-the-deployment-spec`, which runs after this change and reuses its
script.

The owner decided on 2026-11-05 that a spec over the cap is split by
subject and the cap is not raised (`split-the-testing-capability`, Why).
`split-the-testing-spec-by-subject` (archived 2026-11-15) is the method:
ids are a namespace, not a directory, so every moved requirement keeps its
id, text and scenarios byte for byte and no citation changes. An earlier
draft of this change measured both specs at 164202 and 180009 bytes and
moved three and one groups; both specs have since grown by 25000 and 9000
bytes, and that draft would have left `verification` at about 143000 and
`coding-loop` at about 134000, with no room for the requirements that
open changes add. This version moves more subjects, so each source ends at
about 35 to 55 percent of the cap.

## What Changes

- **Eleven subjects leave for new capabilities**, each requirement kept
  with its id, text and scenarios byte for byte (the identity mapping of
  `split-the-testing-spec-by-subject` D1). Sizes are the bytes from a
  requirement's title line to the line before the next title, measured on
  223de52c0. An id that an open change modifies is not moved now (design
  D3).

| From | New capability | Subject | Moved now | Bytes |
|---|---|---|---|---|
| `coding-loop` | `skill-install` | installing the shipped skills and the loop's MCP entry for each agent | FR-128 to FR-131, FR-380, FR-383 | 13130 |
| `coding-loop` | `staging-deploy` | the loop's staging deploy: release build, install, rollback and hold | FR-045, FR-046, FR-309, FR-320, FR-398 to FR-400 | 12190 |
| `coding-loop` | `landing` | landing lanes, the base they land on, and the rehearsal and preflight before it | FR-238, FR-252, FR-255, FR-256, FR-258, FR-266, FR-268, FR-274, FR-288, FR-290, FR-315, FR-318, FR-360, FR-386 | 17765 |
| `coding-loop` | `coder-sessions` | how a coder session is formed, batched, budgeted, rotated and costed | FR-033, FR-034, FR-051, FR-052, FR-242, FR-244, FR-245, FR-254, FR-279, FR-281, FR-283, FR-287, FR-289, FR-347, FR-349, FR-350 | 33384 |
| `coding-loop` | `loop-watch` | the watch, the inbox, stalls, retries and the loop's metrics | FR-234, FR-235, FR-248, FR-250, FR-272, FR-273, FR-275, FR-280, FR-286, FR-312, FR-314, FR-316, FR-317, FR-319, FR-516, FR-517 | 28233 |
| `coding-loop` | `loop-resources` | what a loop process holds on its machine: turn limits, database connections, processes, gate logs, worktrees | FR-259, FR-263 to FR-265, FR-321, FR-322, FR-374, FR-375, FR-381, FR-382, FR-387, FR-388, FR-412, FR-413, FR-475 | 19096 |
| `verification` | `spec-process` | what is checked about specs, ids, locks, changes, approvals, the archive and the roadmap | FR-058, FR-070, FR-072 to FR-078, FR-080, FR-994, FR-1012, FR-1069 to FR-1072, FR-1074, FR-1075, FR-1105, FR-1158 to FR-1160, FR-1177, FR-1187, FR-1188 | 35572 |
| `verification` | `derived-tests` | tests derived from declarations: examples, properties, renderers, journeys | FR-001 to FR-004, FR-006 to FR-019, FR-029 to FR-033, FR-035 to FR-037, FR-059, FR-062, FR-063 | 29116 |
| `verification` | `mutation-testing` | mutation runs, their scope, operators and reports | FR-021 to FR-028 | 9308 |
| `verification` | `gate-lessons` | the failure journal, the friction report and promoted lessons | FR-1013 to FR-1018, FR-1076, FR-1106, FR-1107 | 14018 |
| `verification` | `boundary-compiler` | the boundary compiler, its opt-out ratchet and the adoption tool | FR-083, FR-085 to FR-092 | 8401 |

- **Thirty ids wait for the open changes that modify them** (design D3,
  scan of `openspec/changes/*/specs/**` on 223de52c0) and move in a
  one-id follow-up when that change archives (task 5.2):

| Capability they join | Ids | Open change that modifies them |
|---|---|---|
| `landing` | `coding-loop/FR-249`, `FR-251`, `FR-260`, `FR-261` | `stabilize-the-loop-and-main-gate` |
| `landing` | `coding-loop/FR-253` | `decide-overflows-and-base-moves-by-a-standing-setting` |
| `landing` | `coding-loop/FR-257` | `start-and-hand-back-a-lane-by-command` |
| `landing` | `coding-loop/FR-351` | `derive-gate-records-on-the-proven-tree` |
| `coder-sessions` | `coding-loop/FR-021` | `review-and-land-a-finished-change`, `stabilize-the-loop-and-main-gate` |
| `coder-sessions` | `coding-loop/FR-053` | `raise-the-loop-bash-timeout` |
| `coder-sessions` | `coding-loop/FR-243` | `decide-overflows-and-base-moves-by-a-standing-setting` |
| `coder-sessions` | `coding-loop/FR-246` | `derive-gate-records-on-the-proven-tree` |
| `coder-sessions` | `coding-loop/FR-282`, `FR-285` | `weigh-the-session-spend-by-token-price` |
| `coder-sessions` | `coding-loop/FR-348` | `run-a-task-after-the-tasks-it-builds-on` |
| `loop-watch` | `coding-loop/FR-233`, `FR-313` | `keep-the-inbox-to-decisions` |
| `loop-watch` | `coding-loop/FR-236` | `weigh-the-session-spend-by-token-price` |
| `loop-watch` | `coding-loop/FR-237` | `fix-three-product-lane-tooling-defects-found-on-1115` |
| `loop-watch` | `coding-loop/FR-271` | `wait-less-on-dependency-chains` |
| `spec-process` | `verification/FR-071` | `budget-the-ratchets-with-headroom`, `pay-down-the-ratchet-rows` |
| `spec-process` | `verification/FR-079` | `count-a-gate-catch-once-per-fix` |
| `spec-process` | `verification/FR-1011`, `FR-1178` | `wait-less-on-dependency-chains` |
| `spec-process` | `verification/FR-1031` | `renumber-approved-ids-through-a-proposed-contract` |
| `spec-process` | `verification/FR-1073` | `check-the-archived-tree-before-an-archive` |
| `derived-tests` | `verification/FR-005`, `FR-034`, `FR-060`, `FR-061` | `derive-verification-from-declarations`, `make-the-test-kits-catch-a-products-faults`, `catch-on-commit-what-the-push-catches` |
| `mutation-testing` | `verification/FR-020` | `run-mutation-testing-on-demand-and-weekly` |

- **Sizes after the move** with about 250 bytes of Purpose and header per
  new spec, the waiting ids still in place: `coding-loop` about 65500,
  `verification` about 93000. The new specs start at 8700 to 33700. After
  the follow-ups, `coding-loop` falls to about 22800 and `verification` to
  about 77000.
- **`ops/scripts/check_split.exs` reads any source spec** and a new
  `ops/scripts/split_specs.exs` writes the deltas from the living spec
  (design D4), so the move is generated and checked, not typed.
- **A new requirement goes where its subject lives.** One sentence in
  `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`
  tells a spec lane which capability holds which subject, with an id from
  `mix gatehouse.openspec.id_next <capability>`.
- **`bring-the-other-specs-under-their-bytes-ceilings` keeps its five other
  specs**; its `verification` row was dropped by its SCR-001
  (`status: accepted`), so no id moves twice.

## Non-Goals

- Raising `spec_cap:` or adding a per-spec row.
- Renumbering, rewording or re-wrapping any requirement or scenario.
- `deployment` (`split-the-deployment-spec`) and the specs of
  `bring-the-other-specs-under-their-bytes-ceilings`.
- Editing any test, tag, baseline or lock digest.
- Retargeting the requirements that open changes ADD to `coding-loop` or
  `verification` (design D3): each owning lane files them under the right
  capability when it next merges `main`.

## Capabilities

### New Capabilities

- `skill-install`, `staging-deploy`, `landing`, `coder-sessions`,
  `loop-watch`, `loop-resources`, `spec-process`, `derived-tests`,
  `mutation-testing`, `gate-lessons`, `boundary-compiler`: the subjects of
  the table.

### Modified Capabilities

- `coding-loop`, `verification`: requirements leave with their ids.

## Impact

- `openspec/specs/coding-loop/spec.md`, `openspec/specs/verification/spec.md`
  and eleven new `openspec/specs/<capability>/spec.md` files (at archive).
- `ops/scripts/check_split.exs` (generalised) and the new
  `ops/scripts/split_specs.exs`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`:
  one sentence.
- No product code: ids, text and tags do not change.
