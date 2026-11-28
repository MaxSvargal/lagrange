## Why

Every Lagrange and RESHER landing of 2026-11-26 to 2026-11-28 went through trainq.sh, a 2,149-line shell script in the orchestrator account on 130 (input copy trainq.sh), not through the platform's land queue (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`, `coding-loop/FR-155`). Its header says it is a stopgap "until the platform change keep-one-train-in-flight lands; then this script is retired". Most of its verbs now have an approved platform change, but two do not, and nobody can say when the script may be retired, so the orchestrator keeps patching it by hand: 13 of the last 300 hand decisions edit, install or restart it (for example `2026-11-27T21:30Z landedref`, `2026-11-28T01:03Z trainq-landed`).

The two verbs with no platform route:

- **hotfix** (trainq.sh line 1988, do_hotfix): the owner's grant of 2026-11-27 (translated: "the orchestrator may skip any check to apply a hotfix") is carried out only by this script. 20 hand decisions name a hotfix; 7 hotfixes landed in 32 hours (`hotfix-refusaldir2`, `gaterace-hotfix`, `ceil88-1128`, `rs137-hotfix`, `lgsync15-1128`, `lgregmem-1128`, `lgmemrow`), each followed by a hand-watched proof (`rs137-prove`, `rs137-green`, `rs137chk+ceil88chk`).
- **static-red attribution** (staticcheck and staticprobe, rscheap-1128): a train red only on a static step (format, credo, openspec.check, reachability) is pinned on the entry whose diff holds the files the findings name, instead of bisected. Approved `eject-a-landings-culprit-by-its-failing-tests` (`coding-loop/FR-1586`) pins test reds only.

## Evidence

- trainq.sh usage block (lines 10 to 19 of the input copy) lists 21 verbs; design.md's table maps each to the change that carries it and its built state.
- decisions-tail.tsv: 20 lines name a hotfix, 13 edit or restart the bridge, 41 requeue an entry by hand.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:482`: `command/3` has `enqueue`, `run` and `status`; no hotfix.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/split.ex:66`: the red plan splits or holds by the whole tree; no static attribution.

## What Changes

- **`coding-loop/FR-1621`: `mix gatehouse.land hotfix NAME BRANCH --grant ID --reason TEXT` lands a branch before its checks and proves main after.** It lands BRANCH on the base by fast-forward, or by a merge commit written without a worktree when the merge is clean, pushed without force; it refuses a conflict, an agent caller and a grant the grants table does not hold for `hotfix`. It writes one land-log row with what was skipped, the trains in flight and the undo ("fix forward"), starts the full prepush of the new base on the check host with bounded retries of a refusal, and records `green`, `unproven` (the check host refused every try) or `red`. A red opens one inbox item `fixforward:NAME` for the orchestrator with the red steps and tests; it never reverts. Held entries whose red names only tests the hotfix changed go back to the queue.
- **`coding-loop/FR-1622`: a static red is pinned on the entry whose diff holds the files its findings name.** For a train of more than one entry red only on steps of `land: [static_steps:]`, the lander reads the files the findings name; exactly one entry whose own diff holds them is held with the step and the findings, and the rest form the next train at once; none or several fall back to the halves of `coding-loop/FR-850`.
- **`coding-loop/FR-1629`: the bridge's verbs are a tracked table and its retirement is a check.** `ops/bridges/trainq.tsv` names each verb and behaviour of the bridge with the requirement that carries it in the platform. `mix gatehouse.land bridges` prints each row with the state of that requirement's tasks (built, partly, not built, none) and one line `retire: yes|no (N of M)`. A row naming a requirement no change or spec declares is a finding of `openspec.check`.

## Non-Goals

- The verbs the approved changes already carry (design.md table): this change neither restates nor reorders them.
- Retiring the bridge itself: a person decides when `retire: yes`; the platform only reports.
- Lagrange hotfix rules beyond the owner's grant: who may call the verb is the grants table's (`read-the-stewards-standing-grants-from-one-table`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1621`, `coding-loop/FR-1622` and `coding-loop/FR-1629`.

## Metric

- `train_bridge_verbs_without_platform_route`: bridge verbs no approved change carries: 2 of 21 on 2026-11-28 (hotfix, static attribution). Target 0.

## Impact

- Package `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` (verbs `hotfix` and `bridges`), `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/split.ex` (the static plan), a new tracked table `ops/bridges/trainq.tsv`, a check row in `openspec.check`, and tests in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_hotfix_test.exs`.
- Package `lagrange_loop`: the `fixforward:` inbox item through the train's tick (`packages/lagrange_loop/lib/lagrange/loop/train.ex`).

## Consumers

- The Lagrange and RESHER land queues on 130: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` gains the hotfix verb the orchestrator now runs as trainq.sh hotfix.
- The orchestrator: `mix gatehouse.land bridges` answers "may the bridge go" from the repository instead of from memory.
- Approved `keep-one-train-in-flight` and `carry-the-train-bridges-verbs-into-the-land-queue`: their rows in the table show what is left to build.

Cost: about 4 tasks in `gatehouse_openspec`, one in `lagrange_loop`, and a tracked table that a person keeps when the bridge gains a verb.
Escape hatch: the bridge keeps running until a person retires it; `hotfix` refused for lack of a grant leaves the bridge's verb as the route.
