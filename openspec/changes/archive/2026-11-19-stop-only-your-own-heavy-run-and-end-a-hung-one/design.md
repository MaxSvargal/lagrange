## Context

See proposal.md, Why. A queued heavy run is a ticket and a runner (`Gatehouse.HeavyRun.Queue`, `testing/FR-1239` to `testing/FR-1241`). The runner is a detached `elixir` process, a systemd user unit where one runs, that holds the seat and runs the command as an Erlang port (`Gatehouse.HeavyRun.Queue.Runner.execute/2`). Its only stop is the run's `--timeout`: TERM to the port's OS pid, KILL 10 s on. `cancel/2` ends only a `queued` ticket. `Gatehouse.Tests.ReachReplay` writes each fault into the source file and writes the original back in an `after`.

## Evidence

- 2026-11-17 11:09 UTC, the Mac (orchestrator's report): a session ran `pkill -f "mix prepush"` to stop its own run; a queue run of the train's prepush, about an hour in, got `SIGTERM`. Its log held only the BEAM's `SIGTERM received - shutting down`.
- MEASURED 2026-11-17 on the Mac: `elixir -e 'Process.sleep(20000)'` sent `kill -TERM` printed `[notice] SIGTERM received - shutting down` and exited 0. A queue run whose command is a BEAM records exit 0 for a kill.
- MEASURED 2026-11-17 on the Mac: Perl 5.34 `POSIX::sigaction` with `SA_SIGINFO` handed the handler the sender's pid and uid for a TERM sent by `kill` from a child shell.
- 2026-11-16 (orchestrator's report): a heavy holder ran 5 hours with no output and no CPU, and every heavy run waited behind it.
- `mix gatehouse.reach.replay` killed mid-run (orchestrator's report): the injected `raise "gatehouse.reach.replay: injected fault"` stayed in a source file.

## Goals / Non-Goals

**Goals:** a session stops only the run it names; a signalled run is red and says who sent the signal; a hung run frees its seat in bounded time; a replay never leaves a fault on disk.

**Non-Goals:** see proposal.md; also the BEAM's own reaction to TERM, which stays its default.

## Decisions

- **D1. A cancel of a running run goes through its ticket.** Under the queue lock `cancel/2` writes `cancel` into the running ticket: the note and the caller's pid, command line (`ps -o args=`) and working directory. The runner reads its ticket once a second and stops the command (D4). The cancel then waits until the ticket is final, up to the stop's grace plus 30 s; a runner that died meanwhile is found `lost` by the queue's tending as today. *Alternative:* the cancel signals the command itself. Rejected: it needs the command's pid in the ticket, races the runner's own ending, and the runner would see an unexplained signal.
- **D2. A guard between the runner and the command.** The runner starts `perl priv/heavy_guard.pl RECORD PATH ARGS...` in place of `PATH ARGS...`, so the guard's command line holds the command's words and a pattern kill matches it. The guard starts the command in its own process group, catches TERM, INT, HUP and QUIT with `POSIX::sigaction` and `SA_SIGINFO`, writes the signal, the sender's pid and, read at once, its command line and working directory (`/proc/PID/cmdline` and `/proc/PID/cwd` on Linux, `ps` and `lsof -d cwd` elsewhere) to `ID.signal` beside the ticket, passes the signal to the command's group, and exits with 128 plus the first signal's number whatever the command's own status. Perl is the one runtime on both seat kinds that can read a signal's sender: the BEAM cannot (`os:set_signal/2` gives no sender), macOS ships Perl, and Debian and Ubuntu mark `perl-base`, which holds `POSIX`, Essential. Without `perl` the command starts as today. *Alternative:* a C helper. Rejected: no compiler on a seat is guaranteed. *Alternative:* the runner reads the sender from audit logs. Rejected: root only.
- **D3. A BEAM shutdown notice is a signal.** A command that exits 0 after its output held `SIGTERM received - shutting down` ends 143 with an unknown sender, for a kill that reached the BEAM and not the guard (a pattern that matches only `beam.smp`).
- **D4. One stop path.** A timeout, a cancel and a hang stop the run the same way: TERM to the guard, which passes it to the command's group and KILLs the group 10 s on; the runner KILLs the guard 20 s on. The runner knows which stop it made and names it (`timed out`, `cancelled by ...`, `hung`), and ignores the guard's record of its own pid as the sender. The ticket gains `ended_by`: `timeout`, `cancel`, `hang` or `signal`, with `signal` holding the record.
- **D5. The hang watch.** At enqueue `hang_minutes` is read from the root's `.gatehouse.exs` into the ticket as `hang_ms`, so the runner, which loads no Mix project, needs no config read and a test sets a short value per run. Every `min(60 s, hang_ms / 6)` the runner samples the guard's process tree: its pids and their CPU time (`/proc/PID/stat` on Linux, `ps -A -o pid=,ppid=,time=` elsewhere). A span counts as active when output arrived, the tree's pid set changed, or its CPU time rose by at least 1% of the span. When the last active span ended `hang_ms` ago, the runner stops the run (D4), records exit 124 and `hung`, and appends a `heavy_end` event (`end`, `quiet_ms`) through `Gatehouse.Events.append/4` at the root. A pid-set change counts because a reaped child's CPU leaves the sum. *Alternative:* a separate watchdog process. Rejected: the runner already holds the output stream and the command's pid.
- **D6. The replay's fault guard.** Before writing a fault, `ReachReplay` writes the original and the faulted text into its work directory and opens a `/bin/sh` port that ignores INT, TERM and HUP and reads one line from its stdin. After the replay writes the original back it sends that line and waits for the guard to exit, so a guard never acts on a later fault of the same file. When the BEAM dies in any way, the kernel closes the port's stdin; the guard reads end of file and writes the original back if the file still equals the faulted text. *Alternative:* `System.trap_signal/3`. Rejected: no `SIGKILL` and no `SIGINT`. *Alternative:* a journal restored on the next start. Rejected: the fault stays until then; the clean-tree refusal (D7) covers the case where the guard died too.
- **D7. A clean tree first.** `ReachReplay.run/4` first runs `git status --porcelain` at its root (untracked files included, ignored ones not) and raises naming each path. A dirty tree mixes a person's edit into the faults' verdicts and would hold a leftover fault.
- **D8. Guidance.** The lane protocol skill (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`), the orchestrator's `references/tools.md` row for `cancel`, and `docs/agents/testing-runs.md` say: stop your own heavy run with `mix gatehouse.heavy cancel ID`, the id `enqueue` printed; never `pkill` or `killall` by name, which ends other sessions' runs.
- **D9. Enforcement.** The scenarios of `testing/FR-1354` to `testing/FR-1356` run real queue runners over the fixture of `test/support/heavy_queue_fixture.exs`, with the hang span from a short `hang_minutes`, and assert on ticket states, exit codes and log lines, not on durations. `testing/FR-1357/S2` kills an `elixir` process running the replay with a stand-in test run and waits for the file's content.

## Reuse record

- `Gatehouse.HeavyRun.Queue.cancel/2` and `Queue.Tickets.locked/2`: extended for a running ticket.
- `Gatehouse.HeavyRun.Queue.Runner.execute/2` and its timeout stop: adopted as the one stop path, moved behind the guard.
- `Gatehouse.Signal.group/2`: not adopted; the guard, not the BEAM, signals the command's group, and the runner signals one positive pid.
- `Gatehouse.Mutation.Runner` loads a mutant through `GATEHOUSE_MUTANT` and writes no file: not adopted for the replay, which needs each app's test helper to load the prelude (`verification/FR-1260`) and whose fixtures recompile the faulted file.
- `Gatehouse.Events.append/4`: adopted for `heavy_end`.
- `Gatehouse.HeavyRun.DockerDisk`'s read of `heavy_run:` in `.gatehouse.exs`: adopted for `hang_minutes`.
- `Gatehouse.Tests.Closure`: unchanged.

## Risks / Trade-offs

- [A legitimate run silent and idle for 30 minutes, such as a wait on the Docker VM whose CPU is outside the tree] Its output or a child's start resets the span; a product that needs longer sets `hang_minutes`. The `heavy_end` event counts each stop for review.
- [The sender is gone before the guard reads it] `pkill` exits in microseconds; the record then holds the pid and `gone` for the rest. The pid still tells a session's shell from another one in a process listing taken soon after.
- [A test's output that holds the BEAM notice] Such a run exits 0 only when the notice came from a child that the command reported anyway; it ends red with an unknown sender, which a rerun shows.
- [The guard adds a process per run] One Perl process with no work between signals.

## Migration Plan

None: the guard and the hang watch apply to runs enqueued after the change lands; `heavy_run: [hang_minutes: 0]` turns the watch off. A run already running when the code moves keeps its runner.
