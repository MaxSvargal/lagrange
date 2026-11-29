## Context

The loop's own health items (`Lagrange.Loop.Health`, `coding-loop/FR-272` to
`FR-274`, `FR-431`) are opened by the watch's tick, so they see only what the
watch reads, and nothing while the watch is down. The steward writes its audit
rows to `/var/lib/lagrange/steward/decisions.tsv`
(`packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex:14`), one `start`
and one `result` row per action, the result `ok:`, `escalated:` or `failed:`.
The steward runs every 5 minutes from a system timer
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.timer.j2:7`)
in its own checkout, with the loop database of the loop owner.

## Evidence

Read on 130 on 2026-11-28 between 09:40Z and 10:00Z, by dev1, without
privilege.

1. `/var/lib/lagrange/steward/decisions.tsv`: 622 `result` rows, every one
   `failed`, first 2026-11-19T19:47:55.508056Z, last 2026-11-28T09:47:04.857964Z;
   the last row: `result answer: failed: no model runner for the steward on
   this host`, policy entry `answer-overflow-lagrange`. No `ok` row.
2. `systemctl --failed --plain --no-legend`: `docker.service`, `docker.socket`
   and `lagrange-scratch@dev1.service`. `systemctl show -p
   Result,ExecMainStatus,ExecMainExitTimestamp lagrange-scratch@dev1.service`:
   `Result=exit-code`, `ExecMainStatus=1`, `ExecMainExitTimestamp=Sat
   2026-11-28 05:08:56 MSK` (02:08:56Z).
3. `systemctl --user --failed` of dev1 at 09:50Z: 2 units
   (`xdg-desktop-portal-gtk.service`, `xfce4-notifyd.service`); the 49 failed
   transient `lagrange-answer`, `decide` and `stop` units since 2026-11-21 are
   the brief's count (translated) and were no longer listed then.
4. `systemctl show` of `lagrange-steward.timer`: `TimersMonotonic={
   OnUnitActiveUSec=5min ; ... }`, `NextElapseUSecRealtime=` empty;
   `lagrange-scratch@dev1.timer` has `TimersCalendar` and a
   `NextElapseUSecRealtime`. With `TZ=UTC LC_ALL=C` the times read `Sat
   2026-11-28 09:56:45 UTC`; `systemctl show --timestamp=unix` does not change
   property values on systemd 255. The collector of this change, run as dev1
   for the system scope, wrote exactly these lines.
5. The watch records no tick anywhere: `Watch.tick/2` writes no event per tick
   and the reporter writes state changes only, so a stopped watch leaves no
   trace a reader can age.
6. `inbox` takes no switch on main (`"inbox" => []` in the mix task's table at
   2fb780e25), though `coding-loop/FR-410` and the orchestrator skill name
   `inbox --wait`.
7. The 178 check host's ssh entry for this account is `lagrange-lane-gate` only;
   its verbs are gates, `attach`, `status`, `cancel` and `heavy`
   (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:130`).
   None reads units.

## Goals / Non-Goals

Goals: every automaton the platform starts on the loop host is checked every 2
minutes by a pass outside the watch; each problem is one item the orchestrator
reads in any session and wakes on; each item says what to do and closes itself.

Non-Goals: delivery outside the loop (`coding-loop/FR-356` D8,
`coding-loop/FR-573`); acting on a finding.

## Decisions

- **D1. A separate pass, not a watch step.** The pass is its own command and its
  own timer, so a dead watch, a dead steward and a failed unit are seen by
  something that is neither. It runs as the steward, in the steward's checkout,
  because that account already has a checkout, the loop database and a system
  unit; no new account. *Alternative:* a step of the watch's tick. Rejected: a
  stopped watch is one of the failures to find.
- **D2. Root collects, the pass reads files.** `systemctl --user -M ACCOUNT@`
  needs root, and the pass's account should not get it. The service's
  `ExecStartPre=+` runs only the collector as root; it writes plain
  `systemctl` output to `/run/lagrange-health`, each file replaced whole. The
  parsing lives in Elixir, tested from fixtures that are the real output of
  Evidence 2 and 4. *Alternative:* a sudoers line for the steward. Rejected:
  it widens the steward's account (`coding-loop/FR-366`).
- **D3. Keys fold to what a person fixes once.** A transient unit's run suffix
  folds into its family (`unit:dev1:lagrange-answer`), asks fold per
  repository root (`asks:ROOT`), so 49 failed answer units are one item, not 49.
- **D4. Alert items live under the repository's name.** As the steward's digest
  items do (`coding-loop/FR-516`): the pass runs in the steward's checkout, the
  orchestrator in its own, and `Inbox.items/1` lists both kinds under the
  shared name. `on_wait` runs once per new key; the reason is updated in place;
  a passing check closes the item and writes a `resolved` event, so the history
  of each alert is in the events table.
- **D5. The watch's tick is a settings row.** `watch_tick:ROOT` holds the time
  and the interval, upserted each tick: one row per watch, no event per minute.
- **D6. The check host part waits on a decision.** The pass could read 178's
  units over its seat only through a new read-only verb of `lagrange-lane-gate`
  (a converge of 178 by the orchestrator), or through a second ssh key with a
  forced command. Recommended: a `units` verb printing the collector's output
  for the gate account, and the pass calling it with `--check-host`. Left as
  task 4.1, with `deployment/FR-1617` reserved.
- **D7. Thresholds are constants of the pass.** 5 failed results, 24 hours
  without success, 3 tick periods, 30 minutes of ask, 2 timer periods, 600 s of
  collector silence (`Lagrange.Loop.HealthPass.limits/0`). They become `health:`
  settings only when a host needs another value.

- **D8. The alerts block is the mix task's, not `Status.report/2`'s.** The
  `status` command prints `HealthPass.alerts/1` before the report. `status.ex`
  is loop accounting that `loop.rehearsal` rehearses (`coding-loop/FR-246`);
  the alert block changes no accounting, so it stays outside it.

## Risks / Trade-offs

- [A Mix boot every 2 minutes on a loaded host] -> the service runs at `Nice=10`
  and is a oneshot; the timer's `OnUnitActiveSec` does not stack runs.
- [An ask alert beside `coding-loop/FR-573`'s escalation] -> FR-573 raises an
  ask item past 60 minutes; this pass names asks past 30 as one alert per
  repository. When FR-573 is built the orchestrator decides whether to keep both.
- [The pass itself stops] -> its own timer is one of the timers it checks only
  while another pass runs; a dead-man check is FR-356 D8's (healthchecks), not
  built here.
- [A long steward pass trips the timer check] -> a steward pass over 10 minutes
  delays its timer past 2 periods and is named; that is a real stall.
