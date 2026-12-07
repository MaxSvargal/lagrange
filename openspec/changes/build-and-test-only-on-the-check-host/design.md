## Context

Every process on the loop host that compiles or tests finds `mix` on its PATH: systemd user units through the
account's PATH (`~/.local/bin` first, then mise's shims), `sudo` children through `secure_path`
(`/usr/local/sbin` first), login shells through the profile. The toolchain role owns `/usr/local/bin/mix`
(`packages/lagrange_host/priv/ansible/roles/toolchain/tasks/links.yml:84`) and checks it under a bare
`PATH=/usr/local/bin:/usr/bin:/bin` (`packages/lagrange_host/priv/ansible/roles/toolchain/tasks/links.yml:104`), so a
`mix` in `/usr/local/sbin` and `~/.local/bin` comes first everywhere else and leaves that check green.

The check host already has the seats: `lagrange-lane-gate` takes a seat of a repository, checks a sent bundle out in
its clone with its warm `_build` and `deps`, and runs a command there in a unit, streaming the run log
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1401`).

## Decisions

- D1. One shim, on PATH. `lagrange-mix` decides nothing per caller. Every mix command goes to a seat, apart from
  `mix lagrange.loop` (the VM, which needs the host's units and database), `help` and `--version`.
- D2. The tree goes as a git bundle over the merge base with main: HEAD, then the index as a commit over it, then the
  work tree (`git add -A` in a copy of the index, `_build` and `deps` left out) as a commit over that. The seat sets
  HEAD and the index as sent, so `git diff --cached`, a hook and a `git commit` see what they see here.
- D3. What comes back is the same three commits after the run. The shim applies the diff of the work-tree commits
  to the work tree, sets the index to the run's index, and moves HEAD when the run committed. Nothing else is
  written here, so `_build` and `deps` never come back.
- D4. A mix gate is a light lane-gate gate. Its refusals (busy seats, the idle-core floor) are exit 75 with no seat
  line; ssh's 255 before a seat line is "unreachable" and counts as busy. On either the shim runs the command on the
  loop host only while its one-minute load is under its cores, at nice 19, and otherwise asks again every poll, so a
  run takes the first free seat of either host.
- D5. The VM's build is the seat's `_build/ENV` for the same tree, and `deps` for the same `mix.lock`, kept under
  the account's cache and passed as `MIX_BUILD_PATH` and `MIX_DEPS_PATH`.
- D6. The health check is a collector line per beam: a beam's working directory and its `LAGRANGE_MIX_RUN` marker,
  never its arguments, and one line per repository of the free seats of the check host from `lagrange-lane-gate REPO
  seats`; `build:130` needs both a beam and a free seat.

## Evidence

Sampled on 130.17.17.61 on 2026-11-29 from 07:52Z to 08:12Z (1202 s, 10 rounds), as dev2, read only: `ps -o
pid,etime,comm`, `readlink /proc/PID/cwd`, `MIX_ENV` and the cgroup of each beam, CPU from `/proc/PID/stat`. Load
80 on 16 cores. Beams spent 6.9 cores in all (CPU of beams that lived through at least two rounds):

| origin | cores | share |
|---|---|---|
| dev2 lane worktrees in ~/orch (own compiles, openspec.check, id_next) | 2.16 | 31% |
| dev1 Lagrange slots (`_loop/slots/lagrange-*`), `MIX_ENV=test` | 1.90 | 28% |
| dev2 trains in ~/orch/train*-1129 (trainq's steps) | 1.31 | 19% |
| dev1 RESHER slots, `test` and `dev` | 0.52 | 8% |
| dev1 loop worktrees (`_loop/worktrees`), `test` | 0.36 | 5% |
| loop watch VMs (lagrange-loop-lagrange, -resher) | 0.46 | 7% |
| loop run and answer units in the checkouts | 0.14 | 2% |
| releases, orphan test beams | 0.06 | 1% |

By parent: Lagrange slot tests under a beam started by a `claude` turn through `sudo` (1.04 cores); slot tests
under a beam of a loop unit (0.60); a turn's own `mix` (0.20); RESHER slot tests under `timeout` in a turn's Bash
(0.37); a git hook's `mix` in a RESHER slot (`sh` under `git`, `dev`, 0.12). Short-lived beams between rounds are not
counted, so the figures are a floor.

Read by the orchestrator on 2026-12-02 on the RESHER loop on 130, last 24 hours: 23 task runs, 1 converged, 17
waiting, 91 failed loops. With the shim in place, the plugin's PreToolUse and SessionStart hooks (`mix
gatehouse.openspec.protected_paths`, `mix gatehouse.githooks`) went through it to a seat of 178: 11 minutes and more
per tool call on 130. The shim keeps only `lagrange.loop` here
(`lagrange@195ca9361:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:82`). Not a timed
measurement.

MEASURED 2026-12-04 on 217 (review `docs/harvest/async-checks-review-2026-12-04.md`, W4): all 197 routed loop gate runs of 24 h ran on 217; 151 record "ssh: Could not resolve hostname check". `./.gatehouse.exs:246` names `check`, 217's `/etc/ssh/ssh_config.d/lagrange-fleet.conf` names only `178.172.172.255`, `/etc/lagrange/heavy-seats.exs` is absent, and the loop user's key is refused by `gate@`, `admin@` and `loop@178.172.172.255`. 178 read 64 cores at load 44 to 50. The coordinator reported on 2026-12-04 that the Lagrange loop on 217 does not use 178; loop `a0248ef1` parked after its precommit tried the route and then ran 30.8 min locally under load 22 until the watch stopped it.
