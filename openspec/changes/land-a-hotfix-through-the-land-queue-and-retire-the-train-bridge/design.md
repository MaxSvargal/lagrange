## Context

The land queue of `coding-loop/FR-155` is built (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43` enqueue, `:252` run, `:443` status), and so are the train's forming (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:84` pick, approvals first, at most `max_lanes`), its red plan (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/split.ex:81`, a head red alone twice stays out) and the watch's intake (`packages/lagrange_loop/lib/lagrange/loop/train.ex:121`). The bridge trainq.sh does all of that and more on the orchestrator account. This design lists what the platform still lacks and adds the two pieces no change carries.

## The bridge's verbs against the platform (2026-11-28, origin/main 2fb780e25)

| Bridge verb or behaviour (trainq.sh) | Platform requirement | Change | Built |
|---|---|---|---|
| add BRANCH, the queue | `coding-loop/FR-155` | land-every-lane-through-one-queue | partly (2 of 12), enqueue built |
| add --approve, --rehearse, --note, --priority; priority ENTRY | `coding-loop/FR-962` | carry-the-train-bridges-verbs-into-the-land-queue | no (0 of 5) |
| intake (refs/trainq-intake tags) | `coding-loop/FR-599` (mirror heads under a prefix) | land-green-lanes-in-host-trains | partly (4 of 6), another form |
| status | `coding-loop/FR-155` | land-every-lane-through-one-queue | yes |
| daemon, tick, settle and max wait, max 3 lanes, approvals first | `coding-loop/FR-848`, `FR-849` | keep-one-train-in-flight | partly (2 of 16) |
| express | `coding-loop/FR-851` | keep-one-train-in-flight | no |
| bisect into halves, red alone twice | `coding-loop/FR-850` | keep-one-train-in-flight | code in Split, unwired |
| harness requeue, redclass, redstats | `coding-loop/FR-820` to `FR-822`, `coding-loop/FR-1590`, `testing/FR-1422` | keep-a-red-runs-log-and-refuse-only-unpassable-faults, class-a-memory-thrash-red-as-the-harness, rerun-an-overload-red-only-where-load-can-change-it | no (0 of 9, 0 of 2, 0 of 6) |
| cheapcheck with the approvals applied | `coding-loop/FR-896`, `FR-897`, `FR-915` | check-a-trains-merged-tree-before-its-slow-steps | no (0 of 4) |
| rehsetcheck, rehsetlocal, the computed rehearsal set | `coding-loop/FR-952`, `coding-loop/FR-834` | answer-an-empty-rehearsal-set-from-the-diff, rehearse-only-the-changes-whose-own-commits-touch-the-accounting | no (0 of 4, 0 of 4) |
| remote checks on 178 with a 130 fallback | `coding-loop/FR-682` | land-a-green-lane-without-the-orchestrator | partly (6 of 9) |
| seedbuild, warmsave | `coding-loop/FR-951` | seed-each-train-checkout-from-a-warm-build-of-mains-lock | partly (3 of 6) |
| speculate, pipe | `coding-loop/FR-1582` | pipeline-the-next-train-behind-the-one-in-flight | no (0 of 6) |
| halves in parallel | `coding-loop/FR-1583` | pipeline-the-next-train-behind-the-one-in-flight | no |
| seats, the capacity guard | `coding-loop/FR-1593` | drop-and-requeue-a-train-entry-and-admit-trains-first | no (0 of 3) |
| closure, focusrun (culprit by tests) | `coding-loop/FR-1586` | eject-a-landings-culprit-by-its-failing-tests | no (0 of 6) |
| supersede (by hand, attic moves) | `coding-loop/FR-953` | supersede-queued-ancestors-and-lift-holds-when-their-cause-lands | partly (2 of 4) |
| drop, requeue (by hand) | `coding-loop/FR-1591` | drop-and-requeue-a-train-entry-and-admit-trains-first | no |
| **hotfix** | **`coding-loop/FR-1621`** | **this change** | no |
| **staticcheck, staticprobe** | **`coding-loop/FR-1622`** | **this change** | no |

Moving the rest costs the open tasks of the rows above: 83 open tasks over 16 approved changes (10, 5, 2, 14, 9, 2, 6, 4, 4, 4, 3, 3, 6, 3, 6 and 2 in the order of the table), most of them in `gatehouse_openspec` and `lagrange_loop`. The cheapest order is the queue options (`FR-962`) and the wiring of the red plan (`FR-850`) first: with those two the land queue takes every entry the orchestrator queues today, and the rest are speed and attribution.

## Decisions

- **D1. The hotfix is a land verb, not a train.** It takes the queue lock (no train forms meanwhile), lands, releases, and proves in the background, as the bridge does (trainq.sh lines 1866 to 1953). It never waits for the flight.
- **D2. A merge commit by plumbing.** `git merge-tree --write-tree` and `commit-tree` on the base clone: no worktree, so no hook runs, which is the grant's "skip any check". The commit message names the verb, the grant and the undo; it has no person trailer.
- **D3. Who may call it.** The grants table of approved `read-the-stewards-standing-grants-from-one-table` (`coding-loop/FR-904`) with kind `hotfix`; until it is built, `land: [hotfix_grants: ["20"]]` in `.gatehouse.exs`. An agent caller (`GATEHOUSE_ACTOR=agent`) is refused.
- **D4. Proof outcomes.** `green`, `unproven` (every try refused with exit 75 or 255, or the mirror did not hold the commit) and `red`. Only `red` opens `fixforward:NAME`; `unproven` opens `hotfix_unproven:NAME`, the case `2026-11-28T01:38Z rs137-prove` met by hand.
- **D5. Requeue of held entries.** An entry held red goes back when every failed step is a test step and every failing test is a file the hotfix changed (bridge `hotfix_changed_tests`).
- **D6. Static attribution reads paths only.** The findings' file paths, matched against each entry's own diff on the train base; no step runs again. A probe run of the bridge (staticprobe) is left out: none or several hits fall back to halves.
- **D7. The table is tracked text, kept by a person or lane.** `ops/bridges/trainq.tsv` columns: verb, requirement, change. The built state is computed, never stored.
- **D8. A hotfix keeps the train in flight (`coding-loop/FR-1647`).** Of the two ways the risk text names (re-judge only the files the hotfix touched, or stack the train on the hotfix), the change takes the re-judge on the merged tree: stacking would re-gate the whole train on top of the hotfix and wait as long as a requeue. The rejudge uses the affected selection of the hotfix's diff (`testing/FR-1374`) over the merged tree, plus the static steps whose inputs the hotfix changed; approved `keep-a-run-whose-base-moved` (`deployment/FR-408`) keeps a prepush seat run on a moved base by the same incremental re-proof, and this decision carries that rule to the land queue's trains. Open for the approving person: whether a train whose rejudge is red is requeued (recommended, as today) or held with the hotfix named.

## Evidence

- Hotfixes by hand in decisions-tail.tsv: `2026-11-27T21:45:19Z hotfix-refusaldir2` (cherry-pick pushed to main fast-forward, own test run and prepush skipped), `2026-11-28T00:31Z ceil88-1128`, `2026-11-28T01:03Z gaterace-hotfix` (by trainq hotfix), `2026-11-28T01:07Z rs137-hotfix`, `2026-11-28T07:24:01Z lgsync15-1128`, `2026-11-28T08:05Z hotfix lgregmem-1128`, `2026-11-28T09:05Z hotfix lgmemrow` (a hotfix whose own row redded 3 hotfix prepushes).
- Hand edits of the bridge: `2026-11-27T21:30Z landedref` (LANDED read the wrong ref), `2026-11-28T01:03Z trainq-landed` (patch installed, daemon restart at a quiet point), `trainq-reapclass`, `trainqrestart` (plan-items.tsv).
- trainq.sh lines 2113 to 2133 (staticcheck, staticprobe) of the input copy: the RESHER static attribution.
- `/home/dev2/orch/trainq/events.log` (read only), 2026-11-28: 7 trains requeued on a hotfix's main move (proposal.md, `## Evidence`), 3 of them voiding the pipelined train behind them.

## Risks / Trade-offs

- [A hotfix that breaks main] -> the proof runs at once and a red opens a fix-forward item; the grant accepts that risk by its words.
- [The table drifts from the bridge] -> each bridge edit by a lane adds its row; the check names rows whose requirement is unknown, not missing rows.

## Open questions

- Should `unproven` retry on its own after the check host frees (recommended: yes, once, at the first free seat)?
