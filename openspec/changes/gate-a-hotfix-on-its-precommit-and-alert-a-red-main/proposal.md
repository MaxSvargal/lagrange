## Why

The owner, 2026-11-29 (translated): "But the precommit is cheap?" and "agreed, apply"; the coder never stops on a question, keep it simple.

The train queue's `hotfix` verb lands a branch on main with no check at all and proves the new main only after, with the full prepush (`do_hotfix`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:1933`). When 178 had no seat for it, the prove gave up as `HOTFIX-UNPROVEN` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:1924`) and nothing followed. On 2026-11-29 two hotfixes and a train left a red `test/async_modules_test.exs` on main for hours: the prove of one hotfix named it as failing alone at 11:06Z, the next train went red on the same test at 11:29Z and was bisected as a real red, and no line of `events.log` said that main itself was red. See design.md, Evidence.

## What Changes

- **`deployment/FR-1683`: a hotfix lands only after the cheap check of its merged tree is green.** The tracked train queue's `hotfix NAME BRANCH` pushes the merged tree (the branch tip, or the plumbing merge commit) to the mirror as `hotfix/NAME` and runs `lagrange-lane-gate REPO step:affected --wait --commit=TIP` on it before main moves. Green: main is pushed and the full prepush proves it after, as today. Red: nothing lands, the branch stays, and one line `HOTFIX-RED NAME STEPS TESTS` names what failed. A run with no verdict (busy, below the floor, unreachable, refused) is tried again with no cap, every 5 minutes from the third try, which logs `HOTFIX-WAIT` once; main moving during the check merges and checks again (`HOTFIX-RECHECK`). The prove after the landing uses the same loop, so it ends green, red or superseded, never unproven.
- **`deployment/FR-1684`: a failure of the base main raises `ALERT MAIN-RED REPO TEST`.** The queue writes the line once per repository, test and main commit for each failing-alone test of a red hotfix prove (it judges main itself), and for each failing-alone test of a train or hotfix check that is known red on its base main (the `base-red.tsv` rows and the learned base reds `red_class` reads, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:307`).
- **`deployment/FR-1685`: the lane gate seats a hotfix check first.** An attached run whose commit is the tip of the mirror's `hotfix/NAME` branch, with the mirror's default branch tip as its ancestor, is exempt from the light-seat rule (`refusal`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1175`) as the main prove of `deployment/FR-1678` is (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1035`) and waits for the next free seat ahead of lane claims, so a full 178 never queues it behind lane runs; only the two oldest waiting hotfix checks go first, a burst queues the rest as any run.

- **`deployment/FR-1683` also: a hotfix that changes a source rule is checked over the whole tree** (`step:source_rules` of the merged tree beside `step:affected`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1683`, `deployment/FR-1684` and `deployment/FR-1685`.

## Non-Goals

- The platform's own landing verbs (`land-a-hotfix-through-the-land-queue-and-retire-the-train-bridge`): this change edits the tracked bridge that `land-every-branch-through-a-platform-train-queue` installs, and retires with it.
- A health-pass alert item for `ALERT MAIN-RED`: the line is written for the queue's readers and the existing `HOTFIX-RED` row; an item of its own is a later change if the line alone is missed.
- Reverting a red main: a red stays fix-forward, as the hotfix verb has it.

## Metric

- Hotfixes landed with no check before the landing: 55 `HOTFIX` lines in `events.log` up to 2026-11-29, all of them; target 0. `HOTFIX-UNPROVEN` endings: 7; target 0.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`: `do_hotfix`, `hotfix_prove`, `red_class`; new `hotfix_gate`, `hotfix_merge`, `hotfix_land`, `main_red`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: the claim's order and `refusal`.
- Tests: `packages/lagrange_host/test/loop_host_trainq_test.exs`, `packages/lagrange_host/test/loop_host_lane_gate_test.exs`.

## Evidence

- 2026-11-30 (orchestrator): hotfix lgstableid-1129 was checked 7 times between 2026-11-29T20:10Z and 2026-11-30T01:36Z; each green or pending check was dropped because another hotfix moved main, though none of those landings touched its files, and each new check queued behind about 15 heavy runs on 178. Main stayed red on one id clash the whole time. The bridge trainq.sh got the rule above as a stopgap the same day (HOTFIX-NORECHECK).
- 2026-11-30 (orchestrator): main went red at 05:00Z on `step:source_rules` (`ALERT MAIN-RED lagrange step:source_rules main=3205577afa44`). A rule added by `62bbfd9a4` (old product names) broke an old test file brought by `857e4ec4a`; every `step:affected` check after it was green because it runs the source rules over the diff only. Fixed forward by hotfix oldname-1130; design D7 closes the gap.
