## Context

See proposal.md, Why. Observed on the loop host dev1 on 2026-11-16 (read-only: `journalctl --user`, `ps`, `cat`; nothing changed):

- Unit `lagrange-loop-87f984d7` (user `dev1`, `Slice=lagrange-runs.slice`, a transient unit from `systemd-run --user`) ran its turns as the pool user `dev2` through `sudo -n /usr/local/bin/lagrange-as dev2 sh -c ... exec env ... claude ...` (`Lagrange.Loop.Agent.Cli`). The loop ended `stalled, exit 12`.
- The stop logged `Failed to kill control group /user.slice/user-1000.slice/user@1000.service/lagrange.slice/lagrange-runs.slice/lagrange-loop-87f984d7.service, ignoring: Operation not permitted`, then `Killing process 965610 (sh) with signal SIGKILL` and `Unit process 965611 (beam.smp) remains running after unit stopped`.
- Three `dev2` processes (`sh -c (mix deps.update lagrange )`, its `beam.smp`, `erl_child_setup`) sat at 0% CPU for 10 hours until a person ran `sudo lagrange-as dev2 kill`.
- The processes are in the unit's control group, so systemd tries to kill them, but its manager runs as `dev1` and may not signal another uid. `sudo` and `lagrange-as` (root, then `setpriv` to the pool user) are not in the way; the kill is simply not made by anyone who may make it.
- `lagrange-as` is installed by the `toolchain` role, `packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2` (task `tasks/as.yml`, root 0755). The `loop_host` role grants `<owner> ALL=(root) NOPASSWD: /usr/local/bin/lagrange-as <user> *` for each pool user (`tasks/checkouts.yml`, file `/etc/sudoers.d/lagrange-loop-pool`, `deployment/FR-264`).
- The shape `sh -c "(mix deps.update lagrange )"` is what `Mix.shell().cmd/2` runs. Its only caller in the platform is `step/4` of `Mix.Tasks.Lagrange.Upgrade` (`packages/lagrange_gen`), which runs `mix deps.update lagrange`, then `mix deps.get`, with no timeout, in whichever checkout the turn is in; `Lagrange.Loop` does not run it. A loop turn runs it when the coder bumps the platform ref. The process tree was gone before it could be read, so the caller is inferred from this shape, not observed. The prepush log of the same day also shows `canary` fetches failing with `Host key verification failed` and `could not read Username for 'https://github.com'`; those fail at once and are not the hang.
- `Ops.Canary` (`ops/lib/canary.ex`) runs its builds with `timeout: :infinity`; it is a candidate for the same deadline, outside this change.

## Goals / Non-Goals

**Goals:** a stopped loop unit leaves no process of its turns running under a pool user; a stalled fetch ends a `mix lagrange.upgrade` step with a message that names it.

**Non-Goals:** see proposal.md.

## Decisions

### D1. The unit reaps by a tag, as the pool user, in `ExecStopPost`

Each turn that runs as a pool user carries `LAGRANGE_LOOP_RUN=<run>` (the run's 8-character id, the same the unit is named after) in its environment, next to `GATEHOUSE_LOOP=1`. The unit started by `Lagrange.Loop.Watch` gets `-p ExecStopPost=` a command, `mix lagrange.loop reap --loop <run>`, that reads the host profile's pool, and for each pool user runs

    sudo -n /usr/local/bin/lagrange-as <user> sh -c '<scan>' sh <run>

where the scan walks `/proc/[0-9]*/environ` (the pool user reads its own), collects the pids whose environment holds `LAGRANGE_LOOP_RUN=<run>`, sends `TERM`, waits a few seconds, then `KILL` for those still alive. It starts no sudo rule and no helper the host does not have: the form is the one a turn already uses, so the existing sudoers entry covers it and `lagrange-as` is unchanged. The tag is per run, so another loop of the owner that uses the same pool user is untouched. `ExecStopPost` runs after the main process ends for any reason and also on each restart of a unit with `RestartForceExitStatus=75`, which is when the leftover would otherwise outlive a restarted run. A reap that fails (`sudo` refused, an account missing) logs the pool user and the exit status and exits 0, so it never turns a stop into a failure.

Alternatives considered:

- A scope for the pool user (`systemd-run --user --scope` as `dev2`, named for the unit): the stop would then be `systemctl --user -M dev2@ stop`, which needs a running `dev2` user manager, a second sudoers rule for the owner, and lingering for every pool user. Three new host obligations for what a scan does with none. Rejected.
- A process-group kill inside `lagrange-as`: `lagrange-as` `exec`s and so is gone while the command runs; keeping it alive to supervise would change a helper every host script uses (`deployment/FR-076`), and a group is left by any `setsid` (`mix` and the agent CLI both use ports and children). Systemd kills by control group, not by group, because groups leak the same way. Rejected.
- Pidfiles: each turn would write one and the stop would read it; a crashed loop leaves none, which is the case that needs the reap. The environment tag is inherited by every descendant for free. Rejected.

### D2. The tag is inherited, so a descendant that clears its environment escapes

`env -i` or a daemon that rebuilds its environment drops the tag. The turn's tree (`claude`, `mix`, `beam.smp`, `erl_child_setup`, `git`) keeps it. If a measured leak turns up, the second criterion is the process's working directory under the loop's checkouts; it is not built now.

### D3. A deadline in `step/4`, killed as a tree, with git and Hex told not to wait

`Mix.Tasks.Lagrange.Upgrade.step/4` runs the fetching steps (`deps.update`, `deps.get`) with a deadline, default 600 seconds, set with `--step-timeout SECONDS` (0 disables). On the deadline it kills the step's process tree and returns the failure the task already reports, with `output` naming the step, the deadline and `git or network`. The existing restore of `mix.exs`, `mix.lock` and `deps/lagrange` after a failed step runs as before. The step's environment gains `GIT_TERMINAL_PROMPT=0`, `GIT_HTTP_LOW_SPEED_LIMIT=1000` and `GIT_HTTP_LOW_SPEED_TIME=60`, so a stalled transfer fails by itself in a minute and a missing credential never waits for a prompt; the deadline is the backstop for what git does not catch (a hung lock, a Hex mirror).

Alternatives considered:

- `timeout(1)` around the command: absent on macOS, where people also run the task.
- The deadline on the whole task: a gate-heavy upgrade step (the upgraders) may take longer than a fetch should, and the message must name the fetch.

### D4. Reuse record

- `lagrange-as` (`deployment/FR-076`) and the pool sudoers rule (`deployment/FR-264`): adopted unchanged; the reap is one more command through them.
- `Lagrange.Loop.Agent.Cli` already builds the `sudo -n lagrange-as` turn command and the environment it carries: adopted; the tag joins `fixed_env/0`.
- `Lagrange.Loop.Watch` already passes `-p` properties to `systemd-run` (`@restart`): adopted; `ExecStopPost` is one more.
- `Lagrange.Loop.HostProfile` already holds the pool (`accounts`, with `user`): adopted for the list of users to reap.
- `Gatehouse` heavy-run queue's `systemd-run` scopes (`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex`): looked at; they run as one uid, so cgroup kill works there. Not adopted.
- `System.shell/2` with `:stderr_to_stdout` and `Task.yield/2` in the task's own module: adopted for the deadline; no new dependency.

## Risks / Trade-offs

- [The scan reads `/proc/*/environ` of every process of the pool user, a few hundred] → it reads only what the user may read, and runs once per stop.
- [A reap that kills a turn of a restarted run of the same id] → the unit reaps in `ExecStopPost`, before the restart starts the next main process, so no turn of the new run exists yet.
- [The deadline kills a slow but healthy fetch] → 600 seconds is more than ten times a normal fetch of the platform ref; `--step-timeout` raises it and the message names the flag.

## Migration Plan

No host declaration changes. A unit started before this lands has no `ExecStopPost`; a running loop gets it when its watch next starts it. Rollback is removing the property.

## Open Questions

- Whether `Ops.Canary` takes the same deadline: its hang would not be the pool leak, and its tests live in `ops`.
