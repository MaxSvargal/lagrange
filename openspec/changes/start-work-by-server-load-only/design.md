## Context

A loop turn takes a machine slot and an account slot in `Lagrange.Loop.Accounts.turn/3`, after `Lagrange.Loop.LoadAdmission.admit?` says yes. The watch starts loops under `Lagrange.Loop.Limits.limit/1`. The owner's rule (2026-11-29, translated): start work only by the load of the servers, never by the number of accounts.

## Evidence

- MEASURED 2026-11-29 on 130: `/proc/loadavg` 96.52 on 16 cores (`nproc`); the host profile `~dev1/.config/lagrange/loop_host.exs` has `load_per_core: 2.5` and `accounts: [[name: "dev1", turns: 10], [name: "dev2", user: "dev2", turns: 20]]`. The bound is 2.5 x 16 = 40, the hold line of the brief `waiting: load 105.2 over 40`.
- The per-account cap: `lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:345` and `lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:348`.
- The bound, its halving and the idle exception: `lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:36` and `lagrange@555b553c2:packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:41`.
- The role's sum: `lagrange@555b553c2:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/turns.yml:8`; the watch reads the stored limit first: `packages/lagrange_loop/lib/lagrange/loop/limits.ex:42`.
- The seat report every check seat answers: `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:183` (`lagrange-lane-gate REPO heavy seat --json`, `cpus` and the five-minute `load`), cached 30 s per process.
- The database role sizes the loop's connection limit from the rows' `turns`, 16 per row when unset (`packages/lagrange_host/priv/ansible/roles/databases/defaults/main.yml:34`): connections, not starts; left as is.
- MEASURED 2026-12-04 on 130 by lane lgasyncrev-1204 (`~dev2/orch/rswave/status.log`, window 2026-12-02T14:21Z to 2026-12-04T14:21Z, 5 RESHER slots): the conveyor's own start guards, the same shape as the bound this change removes, left 1237 slot-minutes idle with work pending. CPU at or over 80% (runner.sh line 126) 249 slot-minutes, e.g. 2026-12-03T08:42Z..09:25Z with `running=1`; free disk under 15 G (runner.sh line 129) 562 slot-minutes, e.g. 2026-12-04T09:30Z..11:21Z with `running=1 pending=43..49` at CPU 26 to 80%; account quota 425. Review: `/home/dev1/lanes/rs1202/review-async-1204.md`, F1.
- MEASURED 2026-12-04 on 217 (16 cores, load 26 to 32; review `docs/harvest/async-checks-review-2026-12-04.md`, W6): the room rule shipped in `ea5199f7ef` while this change is a draft, and its machine rule (`packages/lagrange_loop/lib/lagrange/loop/room.ex:44`, load at or over the cores) holds every turn on load the checks make. The hold is placed at `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:33` for every turn through `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:256`; status at 14:40 read "load:/home/loop/loops/_loop/turns: set by loop: waiting: load 26.9 over 16 cores". In 24 h 20 coder turns waited 16,739 s (median 352 s, max 2,749 s); loop `dc460ede` waited 2,750 s for one repair turn, loop `a0248ef1` 1,469 s for task 2.1. The owner's rule of 2026-12-04 (translated): "Checks do not slow down later work in ANY way." The review's step 3 holds a turn only on swap growth and never on a check seat's load.

## Decisions

### D1. One check, `Lagrange.Loop.Room.check/1`

It reads this machine (`HostProfile.reading/0` plus `pswpout` of `/proc/vmstat` read twice one second apart) and the reports of the seats `Gatehouse.HeavyRun.Remote.seats/1` names. Busy for the seats is their summed five-minute load over their summed CPUs; 0.9 or more waits. The machine waits at a load net of steal at or over its cores, or on any page swapped out. A seat that does not answer is left out, so an unreachable CI never stops agents (the user rule).

### D2. `LoadAdmission` keeps only the hold

`admit?/2` asks `Room.check/1` before every turn of a machine, also with no turn running, and keeps the `load:<turns dir>` hold with the reason. `load_per_core` no longer reaches it; the profile key stays for the gate's route floor.

### D3. Accounts are sign-ins

`pick/1` sorts the free accounts by running turns and takes an unlimited slot. Holds, limits and sign-in still skip an account (`coding-loop/FR-013`, `coding-loop/FR-1657`); the one wait line when every account is held stays.

### D4. Tests read no host

`config :lagrange_loop, room: :off` in the package's test config: `Room.check/1` then uses only the readers a test names and treats the rest as idle, so no test reads 130's load or asks 178.

### D5. The role's sum and the row key are deleted

`turns.yml`, its import, the `turns` of the account fact and of the profile template, and the `turns` key of `Lagrange.Loop.HostProfile` are deleted. `turns.yml` belonged to the approved `keep-the-live-cluster` (`deployment/FR-375`), whose contract names `test/loop_host_turns_test.exs`; that file now holds the role's side of `coding-loop/FR-1923/S1`. A profile row naming `turns` loads with the key ignored and a warning naming its row, so a host not yet converged with this role keeps its loops running; converging drops the key (person task 2.2). The operator, 2026-12-01, accepting this as proposed: "Fine, apply it" (translated) (a stale key the platform can tolerate must not stop the loop; 217 refused to start on it). The database role still sizes the loop database's connection limit from the rows (16 per row when unset): connections, not starts.

## Open Questions

- The watch's limit of loops at once falls back to the smaller of the cores and the memory over `run_memory` (16 on 130). That is a count, though not of accounts. Options: (a) recommended, keep it as the machine's guard until the room rule has run a day, then decide; (b) replace it by the room rule with one start per watch tick.
- The room rule holds every turn on 130 while its load is over 16. At the measured 96 nothing starts until builds leave 130 (`lgnobuild130-1129`). Options: (a) recommended, land after the builds move; (b) land now and accept the stop.

## Risks

- The five-minute load lags a burst of starts; the swap check is the fast signal for memory.
- Each turn start on 130 may ssh to 178 for the seat report (at most once per 30 s per process, 20 s timeout).
