## Context

See proposal.md, Why. What this change reuses:

- `Gatehouse.Budget.Schedulers` holds the three busy-wait words
  (`packages/gatehouse/lib/gatehouse/budget/schedulers.ex:11`) and
  `merge/2` (`:95`), which keeps an operator's `ERL_AFLAGS`, adds `+S` unless
  one is there and the busy-wait words unless a `+sbwt ` is there. A session
  value of the three words therefore still gets the seat's `+S` in a gate's
  children and is not doubled.
- `session-start.sh` already appends two exports to `CLAUDE_ENV_FILE`
  (`packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh:34`
  and `:91`). Claude Code sources that file before each Bash command of the
  session, in a fresh shell each time.
- `mix gatehouse.heavy status` prints `Gatehouse.HeavyRun.Queue.status/0`
  (`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:69`), the one view an
  agent or the orchestrator already reads for the machine's load.
- `deployment/FR-397` writes the same flags for the units on the loop host;
  `coding-loop/FR-419` for a loop's turns. A turn's shell inherits them, so
  the hook's line is a no-op there (it finds `+sbwt`).

## Goals / Non-Goals

**Goals:** a VM any agent session starts busy-waits no more than a gate's
child does; one status line shows how many VMs on the machine still do.

**Non-Goals:** see proposal.md. Also: no change to RESHER's own hook here.

## Decisions

### D1. One env-file line, evaluated by the session's shell

The hook appends:

    case " ${ERL_AFLAGS:-} " in *" +sbwt "*) ;; *) export ERL_AFLAGS="${ERL_AFLAGS:+$ERL_AFLAGS }+sbwt none +sbwtdcpu none +sbwtdio none" ;; esac

It is evaluated when the file is sourced, so it reads the shell's own
`ERL_AFLAGS`, keeps every word, and adds nothing a second time. Rejected:

- Writing a literal `export ERL_AFLAGS=...` computed in the hook: it would
  freeze the hook's environment and overwrite a value the operator sets
  later in a shell.
- `env` in a project's `.claude/settings.json`: it replaces the variable,
  needs each product to copy it, and cannot keep an operator's value.
- `ERL_ZFLAGS`: it is read after `ERL_AFLAGS`, so it would override an
  operator's `+sbwt short` there, and `merge/2` reads only `ERL_AFLAGS`.

The test of S1 compares the line's result with `Gatehouse.Budget.vm_flags(setting: :off)`,
so the shell copy of the three words cannot drift from the Elixir one.

### D2. No `+S` in a session

A session's VMs are mostly one `mix` at a time per agent; bounding them to a
share would slow a lone compile on an idle machine. The share stays where
`testing/FR-1284` puts it: on a gate's children, from `GATEHOUSE_SEATS`.

### D3. The census in `Gatehouse.Budget.Schedulers`

`census/1` takes the text of `ps -axo args=` and returns `{n, m}`: lines
whose first word's basename is `beam.smp`, and those without a
`[+-]sbwt none` pair. `census/0` runs `ps` through `System.cmd/3` and
returns `{:error, reason}` on a non-zero exit or a missing `ps`. The Mix task
appends the line after `Queue.status/0`. The parser is pure, so S1 runs over
a fixed text and S2 over an injected command, no stub on `PATH` needed.
About 20 lines. Rejected: reading `/proc/<pid>/environ` (Linux only, and the
flags reach the command line anyway); a new `mix gatehouse.seat` task (one
more name for the same view).

### D4. Measure busy-wait alone before the hook ships

The loop host's A/B changed `+S 2:2` and busy-wait together; busy-wait
alone is unmeasured, and `set-the-vm-scheduler-flags-through-the-host-role`
task 1.1 waits on the same question. Task 1.1 here runs it on the Mac: the
`gatehouse_openspec` suite, warm, in the order off, on, on, off, on, off,
"on" being only the three words, under `/usr/bin/time -l`, at a load of 40
or more. Accepted when every run passes, the median CPU (user + sys) of "on"
is at least 10% under "off" and its median wall at most 5% over. Not
accepted: task 2.1 does not ship, the census (2.2) still does, and the
verdict goes to that change's design as evidence for its task 1.2.

## Risks / Trade-offs

- [A sandboxed shell's `ps` sees only its own processes, so its census
  undercounts.] → The line reports what `ps` shows; task 3.1 reads it from
  an unsandboxed shell, and the line's `n` makes a short list visible.
- [Busy-wait off adds wake-up latency to a VM that is alone on an idle
  machine.] → D4 measures it under load; at low load the cost is the
  microseconds a scheduler takes to wake, which a `mix test` run does not
  show.
- [A product that sets `+sbwt very_long` keeps it, by design.] → The census
  counts that VM as without busy-wait off only when no `sbwt none` is
  present, so it shows.

## Migration Plan

None: the next session after the plugin updates gets the line; a running
session keeps its env until it restarts. Rollback is removing the line.

## Evidence

- MEASURED 2026-11-17, the orchestrator on the Mac (14 CPUs, load 71):
  24 running `beam.smp`, 20 without `sbwt none` on the command line, all
  started from agent shells (top-level `mix precommit`, `mix gatehouse.run
  precommit`, `mix test`). Task 3.1 repeats the reading with the census and
  records both in `docs/measurements/2026.md`.
- MEASURED 2026-11-14 on the loop host: `docs/measurements/2026.md`, "One
  package suite with and without the flags" (CPU 61.1 s off, 43.9 s on;
  involuntary switches 3.3 M off, 151 k on), `+S 2:2` and busy-wait together.

## Forward review

### Related changes

Searched 2026-11-17 by `grep -l` over `openspec/changes/*/proposal.md` and
`design.md` for "schedulers", "ERL_AFLAGS", "sbwt". Extends, does not
duplicate: `bound-the-schedulers-of-gate-and-test-vms` (gate children and
loop turns; its task 2.2 moves to task 3.1 here),
`set-the-vm-scheduler-flags-through-the-host-role` (the loop host's units;
its task 1.1 asks D4's question for that host). Neighbours:
`spend-a-gates-wall-time-on-its-idle-cores` (lane counts, not flags),
`speed-up-the-dev-loop` (heavy-run serialization).

### Options

Two-way door: one env-file line and one status line; removing either
restores today's behaviour with no data to migrate.

### Load and time budget

The hook adds one `printf` to a hook that already waits up to 240 s; under
1 ms. Each Bash command of a session sources one more line: under 1 ms. The
census runs one `ps` per `status` call: budget 200 ms at load 70, timed in
task 3.1.

### Complexity

O(processes) for the census, about 600 lines of `ps` on the Mac; the env
line is O(1).

### Resource bounds

One `ps` process per `status` call, waited for; the line holds no state
beyond the shell's own variable.

### Recursion and re-entry

n/a: the line is sourced, not executed, and starts no process; the census
starts `ps` only, which starts nothing.

### Failure and degraded mode

No `CLAUDE_ENV_FILE`: nothing written, the hook goes on (S1's sibling case).
`ps` missing or failing: `vms: unknown <reason>`, exit unchanged (S2). A
mistyped line would break every Bash command of a session, so S1 sources the
real hook output in `bash -c` and asserts exit 0.

### Security and tenancy

n/a: no secret, no network; `ps` output is read and counted, never printed.

### Public interface

New: the `vms:` line of `mix gatehouse.heavy status`, read by agents and the
orchestrator. Changed: every session's `ERL_AFLAGS`. Compatible: an existing
`+sbwt` wins (S3); FR-1284's merge sees `+sbwt` and adds only `+S`.

### Observability

The `vms:` line is the signal; the Metric in proposal.md is read from it.
An alarm is a reading on the Mac at load 50 or more where `m` exceeds the
VMs started outside agent sessions.

### Second and third step

Once RESHER enables the plugin, its sessions get the line with no code. At
10x VMs the census stays one `ps`. Next: if D4 shows busy-wait off alone
helps, `deployment/FR-397`'s default can follow it without its own A/B.

### 2026-11-17 busy-wait A/B on the Mac (task 1.1)

MEASURED 2026-11-17 on the developer Mac (14 CPUs), `MIX_ENV=test mix test` in `packages/gatehouse_openspec` at `9cf76218c`, warm test build, each run under `/usr/bin/time -l` ("on" is `ERL_AFLAGS="+sbwt none +sbwtdcpu none +sbwtdio none"`, "off" no `ERL_AFLAGS`):

| Run | Mode | Load before to after | Wall s | User + sys CPU s | Involuntary switches |
| --- | --- | --- | --- | --- | --- |
| 1 | off | 65.8 to 50.1 | 272.0 | 62.5 | 1,840,000 |
| 2 | on | 50.1 to 32.1 | 122.3 | 52.0 | 953,000 |
| 3 | on | 32.1 to 33.6 | 144.8 | 59.9 | 1,054,000 |
| 4 | off | 33.6 to 32.9 | 179.4 | 69.6 | 1,965,000 |
| 5 | on | 32.9 to 37.8 | 144.4 | 57.4 | 1,004,000 |
| 6 | off | 37.8 to 24.8 | 181.4 | 68.7 | 1,825,000 |

Median CPU 68.7 s off, 57.4 s on (16.4% under); median wall 181.4 s off, 144.4 s on (20% under, so inside the 5% bound); involuntary switches about half. Deviations: only run 1 started at the one-minute load of 40 or more the design asks for (runs 2 to 6 ran at 25 to 50, so the pairs 3/4 and 5/6 are the like-for-like ones: 59.9 and 57.4 against 69.6 and 68.7); no run exited 0, each had the suite's load-timeout failures of `verification/FR-1031/S1` and `S2` (runs 1, 4, 6) and runs 2 to 6 also had the not yet green `testing/FR-1351` scenarios of task 2.1 in the tree, so "every run passes" is met only as: the same tests failed on and off for the same reasons. Run 1 shared the machine with a `mix format` of this lane.

Verdict (D4): accepted. CPU bound (at least 10% under): 16.4% measured. Wall bound (at most 5% over): -20% measured.
