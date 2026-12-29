## Why

Lanes and hotfixes land code for changes that are still drafts. The tests carry the draft's scenario ids, the work is on `main`, and the change stays `status: draft` with every task open. Nothing reports it: `mix gatehouse.openspec.status` and the roadmap show the change as not started, the closed-task metrics never count its tasks, and its obligations are not tracked until someone notices by hand. `Status` flags a draft only beside a ticked box (`:draft_with_work`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex:376`), and these drafts tick none; the health pass (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:64`) has no finding for them.

## Evidence

- MEASURED 2026-11-30 on Lagrange `main` b3c609038b: 18 open changes with `status: draft` have scenario ids that a `@tag scenario:` test on `main` cites, 128 of their 133 scenarios in all. 16 of them cite every scenario. Every one has 0 ticked tasks (73 open task lines in all). 16 have `origin: agent`.
  Method: the scenario ids of each draft's `specs/**` against the `@tag scenario: "..."` values of every `*.exs` on `main` (`git grep`).

| Change | Scenarios cited | Open tasks |
|---|---|---|
| `build-and-test-only-on-the-check-host` | 14/14 | 4 |
| `check-the-restore-against-the-dump` | 2/2 | 1 |
| `fill-the-gate-host-first` | 6/6 | 4 |
| `fill-the-turns-from-the-product-backlog-first` | 7/7 | 5 |
| `keep-a-user-account-signed-in-as-its-user` | 4/4 | 3 |
| `keep-the-agents-host-disk-free` | 7/7 | 5 |
| `make-the-check-host-judge-each-tree-once` | 5/6 | 5 |
| `make-the-steward-act-or-say-why` | 5/5 | 5 |
| `merge-rehearsal-records-by-the-merged-tree` | 5/5 | 3 |
| `prove-the-loop-end-to-end-every-hour` | 12/12 | 4 |
| `refuse-cyrillic-in-commit-messages-on-every-landing-path` | 23/23 | 5 |
| `rehearse-in-a-scratch-mix-project` | 2/2 | 3 |
| `restart-the-watch-whoever-moves-its-checkout` | 3/3 | 2 |
| `seed-every-env-a-slot-compiles` | 4/4 | 3 |
| `settle-mechanical-stops-before-an-ask` | 6/6 | 4 |
| `settle-process-asks-in-the-runner` | 14/14 | 6 |
| `start-work-by-server-load-only` | 6/6 | 5 |
| `write-the-product-preset-into-the-scaffold` | 3/7 | 6 |

- 2026-11-30, the pilot reconcile of `settle-process-asks-in-the-runner` on lane `settledone-1130`: approve first (`mix gatehouse.openspec.approve ... --by orchestrator --commit`), then tick the tasks whose tests are green on `main`. Ticking first was refused by the pre-push check "ticked without a contract", so the order is fixed by the gates already; only the detection is missing.

## What Changes

- The health pass names each open draft whose scenario ids a test on the checked-out base cites, as the finding `landed-draft:REPO:CHANGE`, with the cited and total scenario counts and the citing test files (`coding-loop/FR-2044`).
- The finding's act names the reconcile order: approve the change through its normal approval, then tick the tasks whose cited tests are green; or drop the draft when the landed code was not meant to implement it. The finding resolves once the change is no longer a draft (`coding-loop/FR-2044`).

## Non-Goals

- Approving or ticking anything automatically. Approval stays with its role and its rules; the finding only names the change.
- Blocking a landing that cites a draft's scenario ids. A hotfix may land first under its grant; this change only makes the gap visible.
- Judging whether the landed tests prove the scenarios; the reviewer does that at reconcile time.

## Impact

`packages/lagrange_loop` (a health pass finding module beside `HealthPass.MainRed`).

## Consumers

- Lagrange's own loop host: the 18 changes above become 18 alert items, one each, in the orchestrator inbox (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`).
  Cost: one `git grep` of the base's tests and one read of the open changes' specs per health pass.
  Escape hatch: the finding is an alert item; closing the item by hand keeps it closed until the change's state changes.
- RESHER's loop host: the same finding over RESHER's `openspec/changes` (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`).
  Cost: the same per pass.
  Escape hatch: the same.
