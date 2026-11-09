## Why

`mix prepush` failed on the Ubuntu 24.04 dev server in `delegated_cancellation_test.exs`, "the limit is the background job, not the shell itself": after `GenServer.stop`, the `/bin/sleep` that `sh -c "/bin/sleep N"` ran was still alive. The same test passed on macOS.

The wrapper signalled only its immediate child's pid, and without a cgroup that pid was all it reached. macOS's `/bin/sh` is bash 3.2, which execs the last command of `sh -c`, so the sleep was the immediate child and was reaped. Ubuntu's `/bin/sh` is dash 0.5.12, which forks it, so the wrapper killed the shell and the sleep was reparented to pid 1. The macOS row of R18 that says a shell's foreground child is reaped measured bash's exec, not reaping.

The cancellation path is muontrap's `kill_child_nicely`, reached by stdin EOF from `Port.close/1` or `GenServer.stop`. It does not go through `Gatehouse.Signal.group/2` or `/usr/bin/kill`; the only `kill` the package runs itself is `Cli.Launch.terminate/2`'s last resort, with a positive pid.

The same gap shipped. A narrowed egress on Linux puts a shell between the wrapper and `bwrap` that starts the host half of the loopback bridge in the background and cannot exec. MEASURED 2026-11-07 on the dev server: each cancelled narrowed launch left that `socat` running under pid 1. `--die-with-parent` took `bwrap` and the sandbox down with the shell.

## What Changes

Landed with this draft:

- The vendored muontrap makes its child lead a process group of its own, signals that group on cancellation, and after the child exits gives the rest of the group the same grace and then `SIGKILL`. A group id of 0 or 1 falls back to the pid, so no path becomes `kill(0)` or `kill(-1)`.
- `delegated_cancellation_test.exs` keeps the failing assertion, adds a forked foreground child (`sh -c "/bin/sleep N; :"`) so macOS measures what dash does, and turns the background-job leak into its inverse, as that test asked. The measured limit is now a descendant that calls `setsid`, which still survives without a cgroup.
- `delegated_confinement_test.exs` asserts that background jobs are reaped through the macOS profile and that a narrowed-egress launch leaves neither its child nor its bridge.
- `wrapper_signal_test.exs` checks which targets the group signal reaches.
- `Cli.Launch`'s unmet `:cancellation` note names the remaining gap: a process that leaves the group.

SCR-001 asks for the `015-FR-011` text to follow, since it still says `sh -c "A & B"` leaks both on a host without cgroups.

## Non-Goals

- Reaping a descendant that leaves the group on macOS, which has no equivalent. On Linux, task 3.3 does it with `PR_SET_CHILD_SUBREAPER` or a cgroup.
- Changing `ex_sandbox`'s bridge shell. It dies of `SIGTERM` without running its EXIT trap, so each cancelled narrowed launch still leaves an empty 0700 directory under the temp dir (task 3.1).
- Sweeping the group when the child exits on its own. Only cancellation changes.

## Impact

- `packages/vendor/muontrap/c_src/muontrap.c`: the only caller in the repository is `lagrange_model_access`'s delegated launch. `lagrange_hosting` declares the dependency and calls nothing in it.
- `packages/lagrange_model_access`: the cancellation, confinement, termination and wrapper signal tests and the `:cancellation` note.
- `ops/seams.exs`: permits the `polls` hits in the cancellation and confinement tests, which wait for OS processes to leave the process table, where no BEAM event exists.

## Consumers

- `packages/lagrange_model_access/lib/lagrange/model_access/cli/launch.ex`:
  every delegated CLI run the loops start. Cost: one more `setpgid` and a
  group signal per cancellation. Escape hatch: a run that must outlive
  cancellation calls `setsid`, the limit the tests record.
- RESHER, axonn and Reelsberry through the loop: none; they see only that
  a cancelled run leaves no process behind.
