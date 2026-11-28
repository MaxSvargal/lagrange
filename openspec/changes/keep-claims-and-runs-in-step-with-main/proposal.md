## Why

On 2026-11-20 two kinds of waste reached production work, and each needed a
person to notice it. The rule the loops follow, that a landing pushes
`main` and `green` together, is in `docs/agents/gates.md:165-175`; the
`## Evidence` section below lists what was read on dev1.

- **A loop spent 1 h 40 min of a loaded host on an archive.** Unit
  `lagrange-loop-1140d441` on dev1 started at 07:18 MSK for
  `bind-drawn-pages-to-the-generated-backend`, whose every task was
  ticked on `main`. Its slot head `51b15da39` ("archive") on top of
  `a3afd98a1` changes only `openspec/` files (the change moved under
  `archive/`, 10 lines of `obligations.lock`, 49 of
  `openspec/specs/platform/spec.md`). The runner still ran the full
  `finish_gate` (`mix gatehouse.run prepush --base main`, pid 2808040,
  1:40:39 elapsed, in `ansible-lint` when read) while the host's load was
  28 to 32 on 16 cores. `coding-loop/FR-269` starts such a change once per
  base commit and lands it through the full `finish_gate`; nothing in the
  rule knows that an archive diff reads no code.
- **Claims outlived the work and missed the work.** A claim stays until a
  person releases it or `claim_lapse` passes, even when its branch has
  landed; and a person's commits on a local branch, local `main`
  included, that tick tasks of a change take no claim at all, so the
  watch starts a loop on a change already being done. A running loop
  goes on with a task that `main` has closed elsewhere until its next
  task boundary (`coding-loop/FR-042`).
- **The loops' base lagged `main` by 18 hours and nobody saw it.** The
  server loops' Lagrange checkouts follow `green`; on dev1
  `/srv/git/lagrange.git` `green` was `4c1f39507`, 50 commits behind
  `main` `a3afd98a1`, because a push of `main` left `green` behind
  (`docs/agents/gates.md` says a landing pushes both). The watch read
  `bind-drawn-pages-to-the-generated-backend` from `green`, where its
  tasks were open, so it ran a change `main` had already finished. The
  orchestrator fast-forwarded `green` by hand.
- **A loop ran a task whose groundwork was missing, three times.** On
  dev1 the loop ran `rebuild-the-gates-on-one-check-kernel` task 4.1 in
  runs `f558cbf8`, `ade2a041` and `063df23c`, each parked "the work it
  builds on hasn't landed", while both changes it depends on had open
  tasks (5 and 9) and its own groups 1 to 3 (waves 0 to 2, "1.1 first")
  were untouched.
- **A dangling requirement id reached a product's `main` with no gate.**
  Axonn's `apps/axonn_admin/lib/axonn_admin_web/product/gateway_live.ex`
  cited `sandbox/FR-335`, held only by the open Lagrange change
  `let-idle-production-apps-sleep`. Axonn's citation check (`docs.refs`)
  runs only in its `openspec.check` gate (prepush and the `pre-push`
  hook); the commits `3748d8cdd` and `9c51f52e2` reached local `main` by
  fast-forward merges (`main@{2026-11-19 19:30:53}: merge
  claude/sandbox-startup-failure-f39d5e: Fast-forward`), which run no
  hook, and local `main` was not pushed, so no gate ever read the tree.

## What Changes

- A claim records its branch's head at each refresh and lapses by itself
  when that head is on the mirror's `main` (the branch landed), or when no
  commit or refresh came for `claim_lapse` (6 hours, the default of
  `coding-loop/FR-344`, kept by a measurement). The watch records one
  `claim_lapsed` event with the reason.
- Gatehouse ships a `post-commit` hook. A commit not on the mirror's `main`
  that touches `openspec/changes/<C>/tasks.md` or carries `Change: C`
  claims C for its branch, or refreshes that claim, through the command a
  product names; it never fails or delays the commit. The watch also
  treats an unmerged pushed branch that touches C's `tasks.md` as holding
  C.
- `coding-loop/FR-269` changes: a change whose every task is ticked on the
  base gets an archive run, not a code loop. The archive run checks only
  what an archive can break: the archive command, the archive steps and an
  `archive_gate` of OpenSpec checks; a `finish_gate` step whose input key
  the archive diff leaves unchanged counts as the base's pass.
- The watch stops a running code loop, keeping its worktree and branch,
  when the base ticks the task it is on or archives its change, and records
  it as `superseded`, not as a person's intervention.
- The watch reads finished and archived changes from the mirror's `main`
  even when its base (`green`) lags, starts nothing for a change finished
  there, and `status` shows `green N commits behind main`; a lag over
  `base_lag_max` (3 hours) opens one orchestrator item.
- The mirror of a repository whose loops follow `green` refuses a push
  that moves `main` and leaves `green` behind, unless the landing command
  marks it as waiting for a proof (`lagrange-green=pending`, the case
  `coding-loop/FR-600` allows).
- The runner checks a change's dependencies before every task run, not
  only in the watch's start rule, and parks it with the cause
  `dependency` without starting a session.
- A task with no `{after:}` marker waits for the earlier `## N.` groups
  of its `tasks.md`, so waves run in their written order.
- Gatehouse's commit gate checks the requirement ids that the changed
  files cite, and a `post-merge` hook checks the whole tree when a merge
  or fast-forward moves `main` outside the landing command; a red result
  is a verdict that refuses the next commit on top until it is fixed.

## Already Covered, Not Repeated

- `lapse-claims-without-a-heartbeat` (`coding-loop/FR-344`, `FR-345`): the
  refresh, the `claim_lapse` lapse on every host, the one inbox item and
  bulk `release`. This change adds the merged lapse and a refresh on every
  commit; it keeps FR-344's default.
- `claim-a-change-for-a-named-branch` (`coding-loop/FR-391`, `FR-392`):
  `claim --branch NAME`. The hook of this change calls it; it adds no new
  manual form.
- `start-a-loop-when-a-change-is-approved` (`coding-loop/FR-042`): updates
  wait for a task boundary. This change adds one exception, a task closed
  on the base, and leaves every other update as FR-042 says.
- `check-the-archived-tree-before-an-archive` (`verification/FR-1301`,
  `verification/FR-1073`): one archive command, checked in a throwaway
  copy. The archive run calls it.
- `land-every-lane-through-one-queue` (`coding-loop/FR-157`,
  `land --archive-done`): archiving a finished change as it lands through
  the queue. The archive run lands through that queue when it exists, and
  through `coding-loop/FR-032` until then.
- `key-each-gate-step-on-its-own-inputs` (`gates/FR-030`) and
  `make-the-commit-the-gate` (`testing/FR-1343`): a step's input key and
  its reuse. The archive run uses those keys; it defines no new key.
- `spend-the-prepush-on-what-changed` (`testing/FR-1290`, `openspec.check`
  without `--all`) and `run-a-gates-cheap-tier-first`
  (`testing/FR-1292`): what the prepush runs for a diff. The
  `archive_gate` is a separate, smaller gate; neither change is changed.
- `catch-landing-failures` (`testing/FR-1411`): a pass is shared between
  worktrees; the citation verdict of this change uses the same record.
- `land-green-lanes-in-host-trains` (`coding-loop/FR-600`): a landing
  moves `green` only on a prepush of the exact tree and otherwise pushes
  `main` alone. This change keeps that rule and only makes the landing
  mark such a push, so the mirror can refuse every other push of `main`
  alone.
- `deployment/FR-258`, `deployment/FR-262`, `deployment/FR-295`: the proof
  that moves `green`, its request and timer, and `Red main:`. This change
  reads their result; it does not change how a proof runs.
- `coding-loop/FR-015`, `verification/FR-1293`, `coding-loop/FR-558`
  (`keep-coding-while-the-train-proves`): when a dependency is met or
  startable. This change enforces the same rule in the runner and adds
  no new meaning of "met".
- `coding-loop/FR-348` (`run-a-task-after-the-tasks-it-builds-on`): the
  task order by markers, shared paths and affinity. This change adds one
  edge source, the group order for unmarked tasks.
- `limit-open-changes-and-reserve-a-hardening-share`: not related; it caps
  open changes, not claims or runs.
- `testing/FR-298` (Gatehouse `CitedIds`): the whole-tree count against a
  ceiling. This change runs the same resolution on the changed files in
  the commit gate and after a merge; the ceiling stays.

## Non-Goals

- Changing `claim_lapse`'s default (the measurement keeps 6 hours).
- Stealing a claim another holder has: an automatic claim that meets one
  reports a conflict and takes nothing.
- Gating `mix host.deploy` on a verdict: it already refuses a head that
  `origin`'s default branch does not hold (`deployment` spec,
  `--allow-unmerged`).
- Resolving a citation against an open change: a citation still needs a
  living spec, so an id from an open upstream change stays out of
  backticks until it lands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-611` the merged and idle lapse,
  `coding-loop/FR-612` the commit claim, `coding-loop/FR-613` the pushed
  branch claim, `coding-loop/FR-614` the superseded stop,
  `coding-loop/FR-615` finished work read from the mirror's `main`,
  `coding-loop/FR-616` the dependency check before each task run,
  `coding-loop/FR-617` ordered task groups;
  `coding-loop/FR-269` modified, the archive run.
- `deployment`: `deployment/FR-453`, the mirror refuses `main` without
  `green` unless the landing marks it.
- `testing`: `testing/FR-1427` the commit gate checks cited ids of the
  changed files, `testing/FR-1428` the `post-merge` check of `main`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Claims` (head and base in the
  ref, the merged lapse), `Lagrange.Loop.Watch` (pushed-branch claims, the
  archive run, the superseded stop), `Lagrange.Loop.Runner` (the
  `archive_gate`), `mix lagrange.loop claim --auto`.
- `packages/gatehouse`: `priv/githooks/post-commit` and
  `priv/githooks/post-merge`, `Gatehouse.Githooks.install/2`,
  `Gatehouse.CommitGate`, `Gatehouse.Verdicts`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.CitedIds` on a file
  list.
- `packages/lagrange_host`: a `pre-receive` template and
  `receive.advertisePushOptions` in `roles/loop_host/tasks/mirrors.yml`.
- `packages/lagrange_loop`: `Lagrange.Loop.Land` sends
  `-o lagrange-green=pending` when it pushes `main` alone.
- Products: `.gatehouse.exs` gains `githooks: [claim: CMD]` and
  `openspec: [cite_check: CMD]`; a product that sets neither gets the
  Lagrange defaults.

## Consumers

RESHER and Axonn take the hooks on their next `mix lagrange.upgrade`; Axonn
names `mix docs.refs` as its `cite_check`.

## Open Questions

None; design.md resolves each at its recommendation.

## Evidence

- dev1, read only, 2026-11-20, while the run held: `systemctl --user status
  lagrange-loop-1140d441` active since 07:18:32 MSK, 2 h 13 min CPU; `ps`
  of pid 2808040 `mix gatehouse.run prepush --base main --json`, 1:40:39;
  `git -C /home/dev1/loops/_loop/slots/lagrange-8671cc63/1 diff --stat
  a3afd98a1 51b15da39` lists only `openspec/` paths; load 27.99 32.33
  31.92.
- dev1, 2026-11-20, read by the orchestrator: `/srv/git/lagrange.git`
  `green` at `4c1f39507`, `main` at `a3afd98a1`, 50 commits and about
  18 hours apart, before `green` was fast-forwarded by hand.
- dev1 `/home/dev1/loops/logs`, read only, 2026-11-20: run `f558cbf8`
  of loop `48edad1a` on task 4.1 `waiting`, ask "the work it builds on
  hasn't landed", kept as `salvage/rebuild-the-gates-on-one-check-kernel/f558cbf8`.
- Claim gaps: `MEASURED 2026-11-20`, design.md, Decision 1, and
  `docs/agents/measurements.md`.
- Axonn: `git log -S sandbox/FR-335` finds only `3748d8cdd`; Lagrange `git
  log -S sandbox/FR-335` finds only `28107ef0a`, inside
  `openspec/changes/let-idle-production-apps-sleep/specs/hosting/spec.md`.
  No `prepush` pass row exists for any commit from `8dfcddec6` to
  `d7d238649`. `ops/lib/gates.ex` lists `docs.refs` only in
  `list(:openspec_check)`.
