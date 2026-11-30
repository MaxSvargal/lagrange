## Context

The check host 178 runs every lane-gate seat and every heavy run of the account `gate` as transient units of one user manager: the lane-gate entry starts the run unit with `systemd-run --user` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1510`), and a run's heavy work is a second unit in `heavy.slice` (`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:53`) whose command runs under the guard (`packages/gatehouse/priv/heavy_guard.pl:155`). They share one uid and one PID namespace, so `kill(-1, SIG)` from any of them reaches all of them, and the account's docker and dbus with them.

## Evidence

- `journalctl --user` of `gate` on 178, 2026-11-30 02:30 to 02:42:30 MSK, read 2026-11-30: 40 lines `Main process exited, code=killed, status=9/KILL`, all at 02:41:42 (16 `lagrange-lane-gate-lagrange-N`, 1 `lagrange-lane-gate-resher-1`, 2 `lagrange-lane-gate-lagrange-run-*`, 19 `gatehouse-heavy-*`, `docker.service`, `dbus.service`); none like it in the 30 hours before. Host state, outside this repository.
- Same journal: `gatehouse-heavy-1795995428449078-ee9b` (seat lagrange-3, tree `f8e6aad8d`, the hotfix check of `tk-seed3-1129`, a tasks.md-only merge onto main `f9373bc20`) ended `code=exited, status=1` in that second, not by the signal; four lane-gate units (`lagrange-11`, `-15`, `-19`, `-21`) ended `code=exited, status=137`; the user manager (pid 4936) kept running.
- 130 client logs of the runs on those seats, `~/orch/hotfix-tk-seed3-1129.check.log.try1` and `~/orch/lgstaleseat-1129.gate1.log` of dev2: the entry printed `lagrange-lane-gate: line 1510: ... Killed systemd-run --user ...` before the ssh connection closed; `hotfix-lgtails-1129.check.log.try1` and `hotfix-memcx-1129.check.log.try1` end `Connection to 178.172.172.255 closed by remote host.` right after `heavy run ...: queued`.
- `strace -e trace=kill /usr/bin/kill -9 -123456` inside `unshare -Urpf --mount-proc` on 130 (procps 2:4.0.4-4ubuntu3.3), 2026-11-30: one call, `kill(-1, SIGKILL`; in the same sandbox `kill -9 -123456`, `kill -s KILL -123456`, `kill -KILL -123456` and `kill -9 123456 -123456` each ended every other process of the namespace, the caller's parent with them; `kill -9 -- -123456` signalled no one; an empty, blank or non-numeric target signalled no one.
- Same sandbox, after this change: under `lagrange-killshield`, `kill -9 -1` (dash builtin) and `/usr/bin/kill -9 -123456` returned EPERM and a sibling `sleep` lived; a kill of one pid still ended it.
- `ops/test/gates/group_kill_test.exs` on main `f9373bc20`: its Elixir pattern refuses a `"--"`, a literal `"-..."` and group-named variables only, so `System.cmd("kill", ["-9", String.trim(pid)])` of a pid file passed (`packages/lagrange_host/test/loop_host_lane_gate_heavy_stop_test.exs:260` on main, `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs:456` on main); its shell scan knows no `env` lead, so `env kill -s KILL "$vpid"` of the stray sweep was never read. With this change both scans were red on that base, naming those files and lines.
- The sending process is not named here: the run logs that would name it on 178 (`~/loops/logs/lane-gate-*.last.log` and the heavy queue logs under `~/.local/state/gatehouse/queue-*`) were outside the read access of the lane that wrote this change, and no tree checked on 178 in that hour adds a `kill` with a negative target (`git diff f9373bc20` of each seat's tree in the reflogs of `~/lane-gate/lagrange-N/.git/logs/HEAD`).

## Goals / Non-Goals

Goals: one run can never end the others by an account-wide kill, and a burst that still happens reaches the orchestrator. Non-goals: the proposal's.

## Decisions

- **D1. A seccomp filter, not a PID namespace.** A PID namespace per run contains `kill(-1)` too, but the heavy queue keeps OS pids that other runs judge: a waiter's pid (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:383`), a holder's record (`packages/gatehouse/lib/gatehouse/heavy_run/records.ex:52`) and a ticket's runner pid. Inside a namespace those are namespace pids, meaningless to the next seat, which would read a live waiter as gone and cancel its run. systemd 255 on Ubuntu 24.04 has no `PrivatePIDs=` either. A filter that refuses `kill` with pid -1 changes no pid any process sees.
- **D2. Refuse only pid -1.** The filter returns EPERM for `kill` whose first argument's low word is `0xFFFFFFFF`, for the native and the x32 call number of x86_64 and for aarch64; every other call passes. A kill of one pid, of a group (`Gatehouse.Signal.group/2`) or of the caller's own group still works.
- **D3. Perl, no compiled helper.** Perl is on every host the guard runs on; `syscall` with `prctl(PR_SET_NO_NEW_PRIVS)` and `prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER)` installs the filter with nothing to build. The role's shield and the guard each carry the nine instructions, as the guard ships in a package and the shield in a role.
- **D4. Fail open, said aloud.** An entry whose shield fails `--check` (another architecture, a kernel without seccomp) runs the command unshielded with one line in the run's output, and the alert still catches a burst: a gate that refuses to run is a worse outage than the one it guards against.
- **D5. The alert reads the journal of the check host.** `lagrange-lane-gate REPO killed` is read only, like `seats`; the collector asks it over the same ssh, and the health pass applies the limit, so the threshold lives with the others in `@limits`.

## Risks / Trade-offs

- [no_new_privs inside a run] -> a setuid program (`sudo`, `newuidmap`) cannot gain privileges in a shielded run. The check host's runs use stubs for both; a run that needs them would fail visibly, not silently.
- [A kill of the caller's own group, `kill(0)`] -> still passes: it reaches only the run's own group.
- [A filter bug that refuses more] -> `--check` exercises kill(-1, 0) only; the tests also kill the shell's own pid under the shield and the guard.
