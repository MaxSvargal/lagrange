## Context

`coding-loop/FR-013` holds a refused account until the refusal's reset and, as approved, resumes the refused session in place after the reset. A loop turn holds a loop slot and a turn slot while it waits. With a 5-hour limit the wait is hours, and every loop slot of the host ends up waiting with no agent process. The usage that brought the limit came mostly from a workload outside the platform, which no part of the platform reads.

## Evidence

- 2026-11-29, host 130, agent session usage weighted as cache_creation + cache_read/10 + output*5: RESHER 1C stand conveyor 64% (`resher-stand.service` of dev1, `/home/dev1/stand-screens/screens/_tools/stand_auto.py`, headless sessions outside the platform), orchestrator lanes 32%, product loops 4% (lane brief lgshare-1129).
- 2026-11-29: 3 Lagrange loop slots hung 90+ minutes after "coder session started" with no agent process, units 03128728, 12d82544, 4b891faa; lanes needed a hand bridge to resume (lane brief lgshare-1129).
- Code: the refusal re-call in `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:139` and the in-turn sleep in `lagrange@48c361e05:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:276`; plain-text CLI lines were dropped by `lagrange@48c361e05:packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:390`.
- Coder context, read by the lane from the loop database `lagrange_loop_dev1` (events of kind `turn`, role `coder`, 2026-11-23 to 2026-11-29). The brief's "67 of 67 turns above 160k, mean 243k" counts summed weighted spend, not context:
  - 2026-11-29: 47 Lagrange coder turns, 8 with a context peak above 160k; peak mean 97.6k, median 81.0k, p90 182.1k, max 223.4k (0.56 of `session_tokens` 400000); weighted mean 301k.
  - 2026-11-23 to 2026-11-29: 0 of 237 turns crossed the soft line of 320k (soft_share 0.8); max 278.3k (0.70); 0 compactions, 0 halts.
  - The peak grows about 30k to 40k per turn in a session: mean 74k on the first turn of a session, 116k on the second, 144k on the third, 160k on the fourth.
  - `batch_tasks` 6 never bound: 114 of 149 sessions held one task, one held five; all 31 rotations were "affinity below batch_affinity 0.2".
  - RESHER runs at the default 220000 with a max of 0.88 and no compaction or halt.

## Goals / Non-Goals

Goals: no loop slot is held by a refused session; a refused run starts again by itself once the CLI accepts sessions; a foreign workload's share of the host's agent usage is an alert before it stops the loops; the loops keep a reserved share.

Non-goals: stopping or throttling a foreign workload; editing approved loop settings.

## Decisions

- **End the turn instead of waiting in it.** The hold stays the one record of a spent account (`coding-loop/FR-013`), and a turn that finds every account held answers `{:error, {:limited, text}}` at once. The sleep loop of `Accounts` is deleted rather than bounded: any bound still holds a slot for the length of the bound.
- **Probe before retry.** A refused run is retried only after a probe session (one turn, no tools, fallback model, through the same `Accounts`) is accepted. The probe runs at most once per watch tick and only while a refused run has waited the settle age, so a spent account costs one small session per tick, never a full coder context. A refused probe re-holds its account.
- **Plain limit lines are refusals.** The CLI may print its limit line as text before any JSON; it becomes a result event with `is_error`, which `Lagrange.Loop.Agent.Stream.limit/1` already reads.
- **Watch without cooperation.** The usage watch reads the session records the CLI writes anyway, so a workload that never calls the scheduler is still named, with its systemd unit read from the cgroup of a running `claude` process (world readable) and the unit's working directory. The read access is the `lagrange_host` role's ACL, not a session script.
- **Scheduler as a draft.** The seat store and the `lagrange-agent-seat` wrapper are specified here and built in a later lane, since a foreign workload must choose to call the wrapper; the watch covers the ones that do not.
- **Settings (report only).** The measured peaks support lowering the Lagrange loop's `session_tokens` from 400000 to the 220000 default: no turn came near 400k, 7 of 47 turns of 2026-11-29 would have met a 176k soft line, and the caps that scale with it (session_spend, change_spend, idle_rounds) are nearly doubled at 400k. Lowering `batch_tasks` would change nothing. The lane edits no setting.

## Risks / Trade-offs

- A refused run waits up to the settle age (15 minutes) plus one tick after the reset before it is retried. Accepted: the slot is free in that time.
- A reviewer refusal ends the finish without a question; the change finishes on its next run.
- The probe spends one tiny session per tick while a refused run waits.
- Reading other homes needs the role's ACL; a home it does not list is not read and is named nowhere.
