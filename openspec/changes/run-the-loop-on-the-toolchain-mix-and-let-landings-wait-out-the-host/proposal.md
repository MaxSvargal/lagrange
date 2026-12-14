## Why

Two faults measured on check host 178 on 2026-12-07.

1. The converge at 05:54Z rewrote `lagrange-loop-resher.service` with `ExecStart=/home/gate/.local/bin/mix lagrange.loop watch`. That file is the loop_host role's `lagrange-mix` (`deployment/FR-1676`), first on the unit's `PATH`, because `Lagrange.Loop.ServiceUnit.write/2` took the first `mix` on `PATH` (line 37 on base `e965e5185`; this change resolves it at `packages/lagrange_loop/lib/lagrange/loop/service_unit.ex:41`). The long-lived loop runner went to a lane-gate seat, crashed with `UndefinedFunctionError LagrangeTestKit.Env.overrides/0`, restarted 23 times, and the loop ran no turns for about 5 h. The orchestrator put a drop-in `30-real-mix.conf` naming `/opt/mise/installs/elixir/1.20.4-otp-29/bin/mix`.
2. `lagrange-lane-gate` refused a train landing `precommit --class land --urgent --wait` with `cpu pressure 20.37 at or over the bound 20 (some avg60); the host is busy`, exit 75. The pressure refusal (`deployment/FR-1586`) applies to a light claim even with `--wait`, which only queues a heavy claim (`deployment/FR-560`), and the landing wait takes a refusal for seats only (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1987`). While lanes keep 178 at PSI 15 to 25, landings starve, against the class order of `coding-loop/FR-1970`.

3. Measured on 178 on 2026-12-07: every loop run unit the watch started crashed at start, 92 loops orphaned since 12-06, no task started for 4 h. The watch builds each unit's command from the first `mix` on its `PATH` (`systemd_run` and `lander_unit` in `packages/lagrange_loop/lib/lagrange/loop/watch.ex`), the wrapper again, which sends `lagrange.loop run` to a lane-gate seat; there `Lagrange.Env.all/0`, compiled for `:test`, called `LagrangeTestKit.Env.overrides/0` on a node without the test kit and died with `module LagrangeTestKit.Env is not available` (stack `Lagrange.Env.all/0` <- `Lagrange.Loop.HostProfile.load!/1` <- `Mix.Tasks.Lagrange.Loop.command/2`). The orchestrator put a drop-in `31-real-mix-path.conf` with the toolchain `bin` first on the watch unit's `PATH`.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/service_unit.ex` on base `e965e5185`: `write/2` sets the unit's command to `executable("mix", path)`, the first executable `mix` on `PATH`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` on the same base: `queue_wait` is set only when `light_gate "$gate"` is false, and the landing wait is entered only when `seat_short "$why"`.
- The orchestrator's measurement on 178, 2026-12-07: unit rewritten at 05:54Z, 23 restarts, drop-in `30-real-mix.conf`; the train landing refused at `some avg60` 20.37.

## What Changes

- **The loop unit runs the toolchain's mix (`coding-loop/FR-2228`, refining `coding-loop/FR-141`).** `setup` writes the unit with the `mix` of the `bin` directory of the Elixir that runs it, never a `mix` found on `PATH`; the unit's `PATH` gets that directory appended when missing, so a loop host's `lagrange-mix` stays first for the commands the loop starts. With no `mix` and `elixir` there, `setup` fails naming the directory and writes no unit. The PATH lookup is removed.
- **The role removes the stand-in drop-in.** On converge, `30-real-mix.conf` of the loop unit goes when the unit's own `ExecStart` names a `mix` with `elixir` beside it, and the running unit restarts.
- **A landing with `--wait` waits out the host (`coding-loop/FR-2229`, refining `deployment/FR-1586`, `deployment/FR-560`).** An attached claim of class `land` or `main` with `--wait` that is refused for the host (a line ending `the host is busy`) waits as a landing refused for seats does: it says `place P, this landing check waits for the host`, lane claims yield to it, and it ends with exit 75 and `waited S s for the host` after `LANE_GATE_LOAD_WAIT_S`.

- **Every unit the watch starts runs the watch's mix (`coding-loop/FR-2236`).** The run, delivery and lander units run the `mix` `setup` takes (`Lagrange.Loop.ServiceUnit.mix/1`), with their reap; their `PATH` stays the watch's. Without it no unit starts and the start is recorded as failed, naming the directory.
- **The environment reader of a test build works without the test kit (`testing/FR-2073`, refining `testing/FR-049`).** `Lagrange.Env` reads `LagrangeTestKit.Env` only when it is loadable at the call, else the OS environment.

## Non-Goals

- Converging any host or bumping a pin: the orchestrator does it after landing.
- An order among several waiting landings; they take the host as it frees, as for seats.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2228` (the loop unit's mix), `coding-loop/FR-2229` (a landing waits out the host), `coding-loop/FR-2236` (every unit the watch starts runs the watch's mix).
- `test-isolation`: `testing/FR-2073` (the environment reader without the test kit).
