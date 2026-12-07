## Context

A loop host proves each landed `main` of its mirror and moves `green` on a pass (`deployment/FR-258`, started by the request of `deployment/FR-262`); each night it proves the tip whole (`deployment/FR-295`). A failed proof writes `<sha><TAB><log or reason>` to `lagrange-green-failed`, and a failed whole proof also writes `<sha><TAB>failed <log>` to `lagrange-green-full`. The forward to the next host holds `main` at `green` (`deployment/FR-443`) except toward a check host (`deployment/FR-1529`), so a red main stops delivery.

What reads the markers today only reports: `mix lagrange.loop status` prints `Red main:` (`coding-loop/FR-238`); the watch records `base_red` and, after `loop: [health: [red_minutes:]]` (default 120), keeps one `red_base` item for the orchestrator (`coding-loop/FR-274`); the health pass, every two minutes on 178 (`deployment/FR-1616`), raises `green:behind` and `green:proofs` (`coding-loop/FR-1648`) and the land queue's `main-red` and `fixforward` alerts (`coding-loop/FR-1968`, `coding-loop/FR-1969`), each an alert item of `coding-loop/FR-1617`. The verdict reactor's `code` rule (`coding-loop/FR-355`) runs the command `LAGRANGE_REACT_LANE` names to start a fix lane; no host sets it.

A loop starts work for an approved change (`coding-loop/FR-015`); `Lagrange.Loop.Watch.run_unit/3` starts one change in its transient unit with an optional branch to continue from (`coding-loop/FR-662`). The runner runs the change's open tasks in a worktree of that branch, gates them, repairs a red finish gate (`coding-loop/FR-641`) and lands through the land queue, which lets a branch land through main's own red (`coding-loop/FR-1968`).

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/health.ex:219`: the `red_base` item is addressed to the orchestrator and starts nothing.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/main_red.ex:31`: the `fixforward` finding's act is "fix forward in a lane from main", for a person or the orchestrator.
- `packages/lagrange_loop/lib/lagrange/loop/verdict_react.ex:246`: the fix lane is the command `LAGRANGE_REACT_LANE`; `git grep LAGRANGE_REACT_LANE packages/lagrange_host/priv` finds nothing, so the start fails on every host with "no lane starter on this host".
- The lane brief of 2026-12-07: `lagrange-green-full` on `/srv/git/lagrange.git` recorded every nightly proof as failed and `green` stayed at 4e546820f; the RESHER train 1 stayed red for hours until the orchestrator looked.
- `openspec validate CHANGE --strict` refuses a change with no delta unless its `.openspec.yaml` names a known schema and `skip_specs: true` (run in a temp tree, 2026-12-07).
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:147`: the preflight validated every change in the tree of `start_at`, `green` or the base, even when the run continues from a named branch, so a change only that branch holds was refused.

## Goals / Non-Goals

Goals: the loop on the proving host starts the repair itself on the first tick after a failed proof; one item and at most one session per red sha; the repair is an ordinary loop session; the orchestrator hears only when the repair is late or failed twice.

Non-Goals: see proposal.md.

## Decisions

- **D1. The watch reads the markers, not the verdict stream.** The markers are what `deployment/FR-258` and `deployment/FR-295` define and what `coding-loop/FR-238` reads; the watch already reads the mirror through `origin` each tick. `lagrange-green-failed` wins; a `failed` row of `lagrange-green-full` counts when the marker is gone, since `deployment/FR-295` keeps the next proof whole until a whole proof passes.
- **D2. One item per sha, superseded by a newer sha.** The key is `main-repair:SHA`. A marker that names another sha is newer, since `lagrange-green` proves forward only; the older item closes with a `main_repair_superseded` event and the new item keeps `red_since`, the time main first turned red, so the alert bound of D5 counts the whole red spell. No failure recorded closes every item with `main_repair_green`.
- **D3. The repair is a generated change on a branch from the base head.** The runner runs OpenSpec changes, so the repair is one: `openspec/changes/repair-main-SHORT-N/` with `.openspec.yaml` (`status: approved`, `skip_specs: true`), a contract with no scenarios, a proposal and one task naming the sha, the log and its last 40 lines, and the rule never to skip, quarantine or exclude a test or raise a timeout. It is committed through a private index with `commit-tree` onto `repair/repair-main-SHORT-N`, cut from the base head (not the red sha: main may have moved), so no hook runs on a tree that is red by definition. The commit carries `Approved-By: runner` and `Approval-Rule: coding-loop/FR-2231`, the runner's approval under a person's written rule (`Gatehouse.OpenSpec.Approve`, `coding-loop/FR-027`); the person's rule is the owner decision of 2026-12-07. The session is `Watch.run_unit/3` with `from:` that branch, so the pool's accounts, the limits, the gates and the landing are the loop's own. The change lands with the fix and is archived as any change is.
- **D4. One session at a time, at most two per sha.** A live loop whose change starts with `repair-main-` blocks a new start, also for a newer sha. A session whose loop converged has landed: no other starts and the next proof decides. A session that ended with any other outcome is one failure; after `MainRepair.tries/0` (2) the item names the failures and waits for a person or a newer failing sha. A start that fails is named on the item and tried again on the next tick.
- **D5. The alert bound reuses `red_minutes`.** `loop: [health: [red_minutes:]]` already bounds a red base at 120 minutes (`coding-loop/FR-274`); a second setting with the same meaning would drift. The health pass reads every open `main_repair` item of the machine, so it needs no checkout of the repository.
- **D6. A run from a named branch validates in that branch's tree.** The preflight's base is the `from:` branch of the first change when there is one, else `start_at`. A resumed run validates the change it continues, which is the tree it runs.
- **D7. The watch routes the start through its own start seam.** In a unit watch the real start runs; a watch given a start function (the tests) calls it with kind `"repair"`; any other watch records "this watch starts no loop unit" on the item and starts nothing.

## Risks / Trade-offs

- [A repair session that edits a test to pass] -> the task forbids it, the runner's task commit runs the `test_integrity` guard, and the landing gates the tree; a weakened test is still a review finding.
- [Two alerts for one red spell: `red_base` and `main-repair:red`] -> accepted for now; the non-goal names the follow-up.
- [The repair change is approved by rule, not by a person] -> the owner's decision of 2026-12-07 is that rule; the change holds only the repair task and its commit names the rule.
- [A proving host whose watch runs in another checkout than the steward's] -> the items are kept under the watch's checkout and the health pass reads them machine-wide.

## Forward review

### Related changes

- `act-on-every-red-verdict-at-once` (draft): its `code` rule (`coding-loop/FR-355`) starts a fix lane through `LAGRANGE_REACT_LANE`; this change gives a red main a starter of its own and leaves that command as it is. Compatible.
- `alert-the-orchestrator-when-an-automaton-fails` (draft): the health pass and alert items this change adds a finding to (`coding-loop/FR-1616`, `coding-loop/FR-1617`). Required.
- `make-the-land-queue-the-one-landing-path` (draft): the landing through main's own red (`coding-loop/FR-1968`) the repair session lands by. Required.
- `gate-a-hotfix-on-its-precommit-and-alert-a-red-main` (draft): its `ALERT MAIN-RED` line is written by the train queue; independent.

### Options

Two-way door: one module, one call in the watch, one in the health pass. Rejected: setting `LAGRANGE_REACT_LANE` on each host (a shell starter outside the loop's limits and landing); a runner mode with a synthetic task and no change (a second path through 6000 lines of runner); a repair change landed on main before its session (a landing that a red main itself blocks).

### Load and time budget

Per watch tick: two small file reads in the mirror and one read of the open items and live loops. Per red sha: one branch commit through plumbing and at most two loop sessions.

### Complexity

O(open repair items + loops of the repository) per tick.

### Resource bounds

One repair session live per repository; two per sha; one open item per repository.

### Recursion and re-entry

A repair session's own landing moves main and its proof writes the next marker; a new red sha supersedes, the live session blocks a second start, and a converged session starts no other for its sha.

### Failure and degraded mode

A start that fails is named on the item and retried each tick; a raise inside the pass is logged and the tick goes on (`MainRepair.watch/3`); a mirror that is not a local directory reads as no failure.

### Security and tenancy

The repair branch is the loop's own; the change it commits is approved by the runner under the owner's written rule, recorded in the commit's trailers. No credentials, no tenant data.

### Public interface

Item kind `main_repair`, keys `main-repair:SHA`, events `main_repair_started`, `main_repair_superseded` and `main_repair_green`, alert keys `main-repair:red:REPO` and `main-repair:failed:REPO`, branches `repair/repair-main-SHORT-N`. Additive.

### Observability

The item's reason names the current state (running, did not start, failed twice); `mix lagrange.loop inbox` lists it; the events record each start and close; the health pass alerts.

### Second and third step

Retire the `red_base` item of `coding-loop/FR-274` in favour of `main-repair:red:`; route the reactor's `code` rule through the same starter.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/health.ex:171-232`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:3243-3260`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:425-445`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:425-426`.
