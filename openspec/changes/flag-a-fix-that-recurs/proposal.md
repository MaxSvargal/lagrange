## Why

Between 2026-11-15 and 2026-11-28, six changes were created that cite `coding-loop/FR-446`, the warm seed per lock key: `free-the-slots-parked-loops-hold`, `rerun-a-red-outside-the-diff-on-a-clean-build`, `seed-each-train-checkout-from-a-warm-build-of-mains-lock`, `seed-each-packages-dependency-build-into-a-slot`, `share-one-read-only-dependency-build-across-slots` and `start-a-slot-from-an-app-build-of-its-base`. Two hotfix merges "without the gate" carried warm or slot code (`00091ef34` on 2026-11-28, `8878b5c55` on 2026-11-29). Each attempt fixed one layer: root deps, train checkouts, the gate shadow, package dependency apps, then orphan package builds. None asked why the previous one did not hold. On 2026-11-29 the owner asked why it was being fixed for the fifth time (translated). The lane lgtestreview-1129 found one root cause under all of them: the seed keeps only the apps a `deps/` directory names (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:225`), which RESHER's layout breaks, and every test shared that assumption.

The same pattern shows outside the warm seed. `packages/lagrange_loop/lib/lagrange/loop/runner.ex` took 62 commits in those 14 days, `packages/lagrange_loop/lib/lagrange/loop/watch.ex` 47, and `packages/gatehouse/lib/gatehouse/tests/lanes.ex` and `packages/gatehouse/lib/gatehouse/gates.ex` 36 each. The id reservation of `mix gatehouse.openspec.id_next` handed this lane five ids that lane branches already held (design.md, evidence 4), a fault lanes had already reported on 2026-11-26. Nothing counts repeats, so a third patch looks exactly like a first.

## What Changes

- **A repeat is a finding (`coding-loop/FR-1905`).** Once a day the health pass counts, over the last 14 days, the changes created that cite each requirement id, and the ungated hotfix merges that touch each library file. Three or more changes on one id, or two or more hotfixes on one file, are a `recur:KEY` alert for the orchestrator, naming the changes or commits with their dates. It is resolved when an approved change's `## Postmortem` names the key.
- **The next change on a repeated id carries a postmortem (`verification/FR-1602`).** `mix openspec.check` reports a draft that cites an id that two or more other changes created in the last 14 days also cite (the draft is the third), unless its proposal has `## Postmortem`. The postmortem lists each earlier change, what proved it, why it did not hold on the host with evidence, the root cause, and a `Decision:` line, `redesign` or `patch`, with its reason. `mix gatehouse.openspec.approve` prints the same finding and proceeds: a person's approval is never blocked.
- The count reads only the tree and git (`.openspec.yaml` `created:`, citations in `proposal.md`, `design.md` and `specs/`, merge subjects), so the check, the health pass and a person all see the same number.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1905` (added). It adds one check to the health pass of `coding-loop/FR-1616`.
- `spec-process`: `verification/FR-1602` (added).

## Non-Goals

- Counting churn as incidents: a file with many feature commits is not a repeat. Only ungated hotfix merges count for files, and only new changes citing an id count for ids.
- Commit subject words: 35 of the 2503 commits since 2026-11-15 have "fix", "red" or "repair" in their subject, because subjects here describe behaviour, so words cannot find repeats.
- Writing the warm seed postmortem: the report of lgtestreview-1129 is that postmortem. The lane lgslotwarm-1129 cites it.

## Metric

- Requirement ids cited by three or more new changes in 14 days with no postmortem: `coding-loop/FR-446` today (6). Target 0 open for more than 2 days.
- Probe: `mix gatehouse.openspec.recur --check` on the loops host checkout, exit 0 when no `recur:` key is older than 2 days without a postmortem.
- Owner: orchestrator.

## Impact

- `packages/gatehouse_openspec`: a new counting module and the `mix gatehouse.openspec.recur` task (prints the table, `--check` exits 1 on a stale key), the finding in `mix openspec.check` and the notice in `mix gatehouse.openspec.approve` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:174`).
- `packages/lagrange_loop`: one check in `Lagrange.Loop.HealthPass.findings/1` (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:139`) over that module.
