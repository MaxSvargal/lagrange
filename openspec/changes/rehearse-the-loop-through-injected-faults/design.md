## Context

`Rehearsal.run/3` builds a scratch product, runs `Runner.run/3` on it inside
a sandboxed store transaction and records the turn. A fault rehearsal needs
the watch as well as the runner, a scripted agent (the runner already takes
`agent` in its options), a scripted load reader (`LoadAdmission.admit?/3`
takes one) and a scratch upstream it can move and hide.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only (loop database through
`lagrange-as -n dev1 psql` with `BEGIN READ ONLY`, dev1 user journals
through `sudo -n -u dev1`), lane loopaudit-1125, report
`~/orch/loopaudit-1125.md`, catalogue rows C2, C3, C9, C10, C11, C12:

- Coder killed: 12 `harness_fault` events `{:agent_exit, 143, ...}` from
  11-21 08:56 to 11-22 17:39 UTC; 10 `reaped` "the answer process N is
  gone". Each left its run `waiting` on a hand answer.
- Diverged base: dev1 `~/loops/lagrange` local `main` 4 ahead and 314
  behind `origin/main` since 2026-11-23 11:59 UTC.
- Overload: turn load hold 5099 min of 10080; 41 Lagrange host-load asks
  closed by a hand answer; 33 Lagrange prepush gates ended `capped` (exit
  75) in the week.
- Lost disk or mirror: `lagrange-loop-resher.service` exited 1 on
  2026-11-22 16:19 UTC with `could not write to file "/tmp/gatehouse-ignored-23170": no space left on device`.
- Process death: `lagrange-loop-lagrange.service` exited 1 on 2026-11-24
  04:20 UTC on `unknown keys [:read_only]` (settings ahead of the running
  code); 7 crash restarts by systemd and 23 `Stopping` of the two watch units in 7 days, each a hand
  restart; 52 `crashed` events "Invalid value provided for worktree" from
  11-22 20:53 to 11-23 12:16 UTC (permission denied removing Ansible
  collection files in a slot).

## Decisions

### D1 One scratch host, five faults in turn

Faults run one after another on the same change so each recovery starts
from a loop that recovered from the one before; a fault that needs the
next to clear is caught as a stuck task.

### D2 Bounds per fault

Coder kill 15 scripted min; diverged base 30; overload 30 after the load
falls; mirror lost 15 after it returns; watch killed 15. A recovery past
its bound is red even when it ends.

### D3 Hand steps are read from the store

The pass check reads the sandboxed store: no `act` event with `by`
orchestrator or person, and no open item addressed to either. The
rehearsal never answers anything itself.

## Risks / Trade-offs

- Until the recoveries of `heal-a-diverged-loop-base`,
  `bound-a-turns-load-wait-and-flag-a-silent-run` and
  `retry-a-run-parked-on-a-machine-fault` land, the fault rehearsal is red
  on those faults by design; it names them.

### D4 The rehearsal is temporary (owner decision)

On 2026-11-25 the owner said (quoted in English; the repository text is English only): "I think this should be temporary
until all the problems are gone; do not forget to plan its removal." Gloss: it should be
temporary until all the problems are gone; plan its removal. The fault
rehearsal is a safeguard for the period in which the recoveries are
unproved, and it carries its own exit.

### D5 The exit criterion is measured by the vitals

The criterion reads only figures the loop already prints:

- `metrics --autonomy` (`coding-loop/FR-887`, change
  `report-the-loops-autonomy-vitals`) over `--days 14`: no figure carries
  `!`, so every autonomy target is met;
- the nightly fault rehearsal records (`coding-loop/FR-889`): 14 nights in
  a row, each `recovered` on all 5 faults;
- hand acts in the window: 0 `act` events by the orchestrator or a person.

All three must hold for the same 14 consecutive days ending on the night
that is read. One red night, one missed target or one hand act restarts the
count. The evidence window is named by its first and last night.

### D6 The loop proposes, a person decides

When the criterion holds, the nightly unit opens one item for the person,
keyed by the criterion and not by the night, so a later night does not open
a second one while it is open. The item names the window, the 14 verdicts
and the vitals read. The loop takes no further step: it does not disable
the job, delete a fixture or edit a spec. The removal is the draft change
`retire-the-injected-fault-rehearsal`, started only after the person
accepts the item. A declined item is closed and reopens only after a new
14-day window that starts after the decline.

## Risks of the exit

- A person who leaves the item open keeps the rehearsal running; it costs
  one scratch host for about 30 minutes a night (see Consumers), which is
  the accepted price of waiting.
