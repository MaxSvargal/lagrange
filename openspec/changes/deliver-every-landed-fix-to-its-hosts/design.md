## Context

Lagrange code reaches a host in three ways: a converge writes the roles and their scripts and records the commit in `/etc/lagrange/lagrange-source` (`deployment/FR-474`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/source.yml:2`); a product checkout compiles the commit its `mix.lock` pins; and the steward and watch run from a Lagrange checkout that `CodeFollow` fast-forwards to `origin/green` between turns (`coding-loop/FR-966`, `packages/lagrange_loop/lib/lagrange/loop/code_follow.ex:200`). A run unit started by the watch (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1181`) keeps the code it loaded until it ends. Green is moved on the mirror by the nightly proof (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:80`). The health pass runs every two minutes as the steward in the steward's checkout and turns findings into alert items (`coding-loop/FR-1617`).

## Evidence

Read on 130 on 2026-11-29 at about 07:30Z, read-only, as dev2:

- `/srv/git/lagrange.git`: `refs/heads/green` is `2bc2fcca7` (committed 2026-11-28T23:23Z); `main` is `555b553c2` (2026-11-29T07:21Z). The bare mirror keeps no reflog of green.
- `/etc/lagrange/lagrange-source`: `commit 301f8d47a`, `tags loop_host`; it holds green.
- `/home/dev1/loops/resher/mix.lock`: `"lagrange": {:git, ..., "c03a645e9..."}`; `git rev-list --count c03a645e9..2bc2fcca7` is 34: green moved past it no later than 2026-11-28T23:23Z, about 8 h before.
- `/home/dev1/prepush/lagrange` (the checkout lanes seed `deps/` and `_build/` from) is at `fac4cf82e`, 272 commits behind green; `/home/dev2/loops/lagrange` (dev2's plugin checkout) is at `fef326486`, 4686 behind.
- `/var/lib/lagrange/steward/lagrange` and `/home/dev1/loops/lagrange` are at `110643c55`, which holds green.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:144`: `findings/1` reads no deployed commit; `packages/lagrange_host/priv/bin/probe-loop.sh:220` compares the source record with the local checkout only, not with green.
- `packages/lagrange_loop/lib/lagrange/loop/crashes.ex:80` hashes the loaded code only when a run crashes; nothing compares a live run's code with the installed build. Run `44e51be2` (brief of 2026-11-29) ran 12 h on the code and pool of its start.
- `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:129`: the steward's `converge` action is a stub that returns an error; nothing starts a converge after green.

- 2026-12-01, the orchestrator: the `start-work-by-server-load-only` code landed on Lagrange main without the converge of person task 2.2 on 217; the host profile there still named `turns: 8`, so every loop command on the new code refused to start, and tests that read the host profile red. The profile was hand-edited; the inventory that renders it is in neither repository, so the next converge can restore the key. A landed change that alters the host profile's keys needs its converge in the same bound as a fix.

## Goals / Non-Goals

Goals: one alert per deployed commit past the bound; no run on old code past one task; a design for closing the loop automatically. Non-goals: the proposal's.

## Decisions

- **D1. One check in the existing health pass, one constant.** `delivery_lag_hours: 2` in `@limits`. The pass already runs on the host where the source record, the product checkouts and the steward's Lagrange checkout live; no new timer, unit or table. The product checkouts are the roots of the host's watches, which the pass already reads from their `watch_tick:` settings for its tick check; a root whose `mix.lock` pins Lagrange by git is read, so no new option. On 130 the steward's own directory holds no product checkout, so its siblings would miss RESHER.
- **D2. Lag is time since green moved past the commit.** Green moves nightly, so a count of commits or the committer time of the oldest missing commit would alert the moment green moves. The pass fetches `origin/green` into its checkout, whose reflog records each move; the start of the lag is the time of the oldest of the newest reflog entries the deployed commit lacks. Without a reflog it falls back to green's committer time, which is never later than the move. A deployed commit the checkout does not know (a lane commit, a fork) is not measured.
- **D3. Old code is "a loaded module differs from its object file".** `:code.modified_modules/0` is the stdlib's answer; once the watch's checkout is fast-forwarded and compiled, every older BEAM on that build sees it. No recorded start commit, no version stamp to keep in step.
- **D4. The run ends between tasks with 75.** The task is the unit the runner commits; `--loop` resumes the loop with its ticked tasks done (the path a wait that ran out takes, `coding-loop/FR-670`). A run on its last task finishes rather than restarting into its finish. Outside a unit the exit is a crash of class `change`, as for a wait that ran out.
- **D5. Auto pin bump plus converge after green (design only).** One rule: *when green moves, every pin and every host follows within the bound, by the paths that exist.*
  1. Product pins: the steward's pin raise (`coding-loop/FR-722`, approved) targets green on every green move instead of past a commit ceiling, and lands through the product's own gate and land queue as `PinBump` does (`packages/lagrange_loop/lib/lagrange/loop/pin_bump.ex:39`); a red gate leaves the pin and the `delivery:lag:pin:REPO` alert stays open. No person: it is a commit through the product's gate.
  2. Lagrange checkouts the host runs from (steward, watch, the prepush seed): `CodeFollow` already follows green; the seed checkout needs the same follower. No person.
  3. A host's roles and installed scripts (130's `loop_host`, 178's `lagrange-lane-gate`): a converge touches the host, so it **needs a person**: the alert `delivery:lag:host:HOST` names `mix host.converge --host HOST` from green, and the steward's `converge` action stays refused until a person writes a policy entry that allows it for named roles (`converge-one-role-of-a-host-by-its-tag`, approved). 178 needs its own health pass or a stamp 130 can read (`deployment/FR-1603`, approved) before its lag can be measured.
  4. Running processes: D4.
  Deleted by this rule when built: the commit ceiling `pin_lag_max` of `coding-loop/FR-722`, and the hand pins of host repositories (`mix.exs` ref plus `mix.lock`) once `--follow-main` (`deployment/FR-1602`) moves them.

## Risks / Trade-offs

- [The steward's checkout has no `origin` or green] -> no finding: the pass cannot measure, and the `steward:checkout:REPO` check names a broken checkout.
- [A pass right after a long outage] -> the reflog shows when the checkout first fetched the move, not when the mirror moved; the lag is understated by at most the outage.
- [A module recompiled with no change of behaviour (a doc edit)] -> the run restarts after its task anyway: one restart per build, at a task boundary, is cheap next to 12 h on old code.
- [`code_moved` after every task while the build keeps changing] -> each restart loads the newest build, so a run restarts once per landed build at most.

## Open questions

- Does `delivery:lag:pin:REPO` replace the `pin_lag` event of `coding-loop/FR-721` (approved, unbuilt)? Options: (a) keep both; (b) build `coding-loop/FR-722` against this alert and drop `FR-721`'s event. Recommendation: (b), one measure of lag.
- `pin-products-to-a-stable-release-tag` (approved, unbuilt) pins products to stable tags, `coding-loop/FR-722` to green. D5 follows green; a person chooses whether stable tags stay the product target.
