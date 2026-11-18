## Context

See proposal.md, Why. Every gatehouse test seam lives in the one
`:gatehouse, :overrides` env key that `Gatehouse.Config.override/1`
reads (`packages/gatehouse/lib/gatehouse/config.ex`), written under a
`:global.trans` lock, so a test that sets the root or the heavy-run port
sets it for the node. `Gatehouse.Ports.free_block/1`
(`packages/gatehouse/test/support/ports.exs`) picks a random block,
probes it and closes the probes, so two tests of one node can be handed
overlapping blocks; that is the reason of 12 serial gatehouse modules.
The gatehouse `test_helper.exs` sets `Mix.shell(Mix.Shell.Process)` once
for the node, and `Mix.Shell.Process` sends each line to the first pid
of `$callers`, so a module that only reads shell lines needs no swap.
`Mix.Tasks.Lagrange.Upgrade` reads the product as `"."`, spawns `mix`
through `sh` in the node's working directory and takes `PATH` from the
node, so its seven test modules `File.cd!` and `System.put_env("PATH")`.
The product side already has per-test seams: `LagrangeTestKit.Config`
(`testing/FR-025`) and `LagrangeTestKit.Env` over `Lagrange.Env`
(`testing/FR-049`).

## Evidence

From the test speed research of 2026-11-17 (Mac lane logs, the Mac
durations store `.git/lagrange-test-passes-durations`, dev1 prepush
7ae68a9f):

- dev1 items: gatehouse-6of6 814 s total, 514 s sync; lagrange_gen 423 s,
  400 s sync; lagrange_kernel 299 s, 220 s sync; ops-rlast-1of2 360 s,
  all sync.
- Mac store, sync module seconds: gatehouse 757 s, lagrange_kernel 64 s,
  lagrange_gen 52 s. The top gatehouse ones: `lanes_one_compile` 110,
  `gatehouse_flake` 75, `heavy_run` 74, `heavy_wait` 54,
  `precommit_offload` 51, `lanes` 44, `gatehouse_install` 38,
  `gate_slot` 26 s.
- Serial counts read by `Gatehouse.Tests.SuiteChecks.counts/1` at
  76cb64beb: gatehouse 47, lagrange_kernel 63, lagrange_gen 11.
- `test_kit_build_test`: one test, 148 s on the Mac, 312 s sync on dev1.
  `lanes_one_compile_test`: 20 runs in one test, about 100 s.

Groups of the gatehouse serial seconds by reason (Mac store):

| Group | Modules | Seconds |
|---|---|---|
| Loopback ports by probe | `heavy_run`, `heavy_wait`, `precommit_offload`, `gate_slot`, `heavy_queue`, `gates_base_refresh`, `heavy_order`, `heavy_run_turns`, `heavy_cancel`, `host_heavy_seat`, `heavy_reboot`, `heavy_run_disk` | 277 |
| Node-wide root, heavy port or reading | `gates_since`, `environment`, `gate_preflight`, `gatehouse_lanes_prune`, `first_red`, `reach_replay`, `telemetry` and the other "sets the gate root" modules | about 50 |
| Lane runner and slot pool | `lanes`, `lanes_alone`, `repeat_pool`, `repeat` | 73 |
| Stays serial | `gatehouse_flake` (it loads the machine's CPUs on purpose), `gatehouse_install` (Igniter runs tasks in this node) | 113 |

## Goals / Non-Goals

**Goals:** a gatehouse, lagrange_gen or lagrange_kernel module that is
serial only because of a node-wide seam runs async; the two single-test
long poles split; nothing they prove is lost.

**Non-Goals:** see proposal.md. No runner code is edited while
`lane/test-lanes-fast` and `lane/merge-small-test-items` are open.

## Decisions

- **D1. Scoped overrides in the setter's process dictionary.**
  `Gatehouse.Config.put_scoped/2` puts the seam under one key in the
  calling process's dictionary and sets a `:persistent_term` flag once.
  `override/1` reads the node-wide keyword as today while the flag is
  unset; once set, it first walks `self()`, then `$callers`, then the
  pids of `$ancestors`, then a lent owner, reading each with
  `Process.info(pid, {:dictionary, key})`, and takes the first scoped
  value. A scope ends with its process, so nothing is cleaned up.
  `Gatehouse.Config.lend/1` records `{pid, owner}` in a public ETS table
  owned by an unlinked holder that monitors the owner and drops its rows
  when it exits. *Alternative:* `NimbleOwnership`, in `mix.lock` through
  Mox. Rejected: gatehouse is installed into products, and a new runtime
  dependency of it for a test seam costs every product; the walk is ten
  lines. *Alternative:* make `put_override/2` itself scoped. Rejected:
  the modules that stay serial rely on processes the application started
  reading the node value.
- **D2. One allocator per node.** `Gatehouse.Ports.free_block/1` takes
  its block from an `:atomics` counter in `:persistent_term`, from a
  random base per node inside the 10000 to 30000 range, so no two callers
  of one node get overlapping blocks; it still probes each port and moves
  on past a taken one. Across nodes (lanes of one machine) the random
  base keeps today's odds.
- **D3. Conversion recipe and proof.** Per module: seams through
  `put_scoped/2`, ports through `free_block/1`, `File.cd!` replaced by
  a `cd:` option or the `:root` seam, no `Mix.shell/1` swap, then
  `async: true` and the `# Sync:` line removed. The task's converted
  files run together, `mix test <files> --repeat-until-failure 20`, only
  while `uptime` reads a load under 12 (a busy host turns every timing
  margin into a flake that is not the module's), and then once under
  the package's whole suite. A module that fails the proof and whose
  cause is not a seam of this change goes back to `async: false` with a
  one-line `# Sync:` reason naming that cause.
- **D4. The upgrade task takes a root.** `Mix.Tasks.Lagrange.Upgrade`
  gains an internal `run/2` (`argv`, `root:`); `run/1` calls it with the
  working directory. Every `"."` becomes the root, every spawned command
  gets `cd: root`, its environment comes from `Lagrange.Env` and its
  executable from `:os.find_executable/2` over the `PATH` that
  `Lagrange.Env` reads. The apps of the product come from
  `Mix.Project.apps_paths/0` only when the root is the loaded project's
  directory; otherwise the root alone, as no upgrade test product is an
  umbrella.
- **D5. lagrange_kernel through the kit's seams.** A kernel module whose
  reason is an app env value the platform reads through the kit's config
  reader takes `LagrangeTestKit.Config.with_config/2`; one whose reason
  is an OS variable takes `LagrangeTestKit.Env.with_env/1`. The
  `shared_sandbox` modules (they commit or rename what no sandbox rolls
  back) stay serial.
- **D6. What stays serial.** Igniter reads the working directory and the
  Mix project stack, which no option scopes: the kernel upgrade modules
  (`wiring`, `upgrade_root_pin`, `upgrade_layout`) and
  `gatehouse_install` keep their reasons. `gatehouse_flake` loads the
  machine's CPUs by design.
- **D7. Runner-adjacent modules last.** `repeat_pool` and `repeat`
  replace the node's registered slot pool `:gatehouse_lane_slots`; making
  it an option touches `Gatehouse.Tests.Lanes`. Their task waits for
  `lane/test-lanes-fast` and `lane/merge-small-test-items` to land and
  then adds the option on the merged runner. `lanes` and `lanes_alone`
  are tried first without a runner edit, since the shell already routes
  per test (Context).
- **D8. The kit build check in two modules.** `test/test_kit_build_test.exs`
  keeps the production half and the `testing/FR-928/S3` tag; a new
  `test/test_kit_reaches_the_test_build_test.exs` holds the test half. Each is
  `async: true` with its own `tmp_dir` and `MIX_BUILD_PATH`, so ExUnit
  compiles the two at once. *Alternative:* seed the scratch build from
  the root's `_build`. Rejected: there is no `_build/prod` to seed from
  on a lane, and a seeded build could hide a kit beam that leaks.
- **D9. The race check in four modules of five runs.** The fixture and
  the run loop move to one helper under `packages/gatehouse/test/support`,
  each module calls it for its five runs with a shard prefix of its own,
  and S4 stays in `lanes_one_compile_test.exs`. S2 of `testing/FR-1338`
  starts two runs from two `Task`s of one test, so "at once" does not
  depend on the scheduler. The slot pool is spawned unlinked and
  shared, so concurrent `Lanes.run/3` calls of one node take slots from
  one pool.
- **D10. Enforcement.** `testing/FR-1333` and `testing/FR-1334` are unit
  tests in gatehouse; `testing/FR-1335` runs two async upgrades over stub
  `mix` scripts; `testing/FR-1336/S1`, `testing/FR-1337/S3` and
  `testing/FR-1338/S1` are ops tests that read the trees; the serial
  ceiling of `testing/FR-081` keeps the counts from rising again.

## Reuse record

- `LagrangeTestKit.Config` and `LagrangeTestKit.Owner` (`testing/FR-025`,
  `testing/FR-029`): the shape is adopted (process dictionary, walk of
  `$callers` and `$ancestors`); the modules are not, as gatehouse does
  not depend on the test kit.
- `LagrangeTestKit.Env` and `Lagrange.Env` (`testing/FR-049`): adopted
  for lagrange_gen and lagrange_kernel.
- `NimbleOwnership`: not adopted (D1).
- `Gatehouse.Tests.SuiteChecks.counts/1` and the `test.ceiling` `sync`
  row (`testing/FR-081`): adopted as the count and its ratchet.
- `Gatehouse.Tests.TmpDir.run/0` (`testing/FR-1261`): adopted for every
  new module's `tmp_dir`.
- `ExUnit --repeat-until-failure`: adopted as the proof of D3.

## Risks / Trade-offs

- [A converted module flakes under load] D3 proves it at a load under 12,
  and the flake rerun of `testing/FR-1006` names a load flake on a busy
  host; a module that flakes at rest goes back to serial with its cause.
- [A higher peak per item] Async modules of one item run at once, so an
  item's measured peak rises; `size-local-gate-slots-by-measured-peak`
  reads the new peaks from the next runs.
- [Two compiles of `lagrange_resource`'s deps at once share `deps/`] Each
  writes only under its own `MIX_BUILD_PATH`; a dependency that builds a
  NIF into `deps/<dep>/priv` finds it built and skips. If a NIF rebuild
  races, the two modules take one shared resource claim
  (`testing/FR-027`) instead of running serial.
- [A process outside every chain reads the node value] D1 falls back to
  the node-wide override and `lend/1` covers a named process; a module
  that needs neither stays serial.
- [The research sync seconds are from loaded hosts] The baseline of task
  0.1 is measured at rest before any conversion, and targets are
  compared against it.

## Migration Plan

None for products: no public API changes; `put_override/2` and
`with_override/3` keep their node-wide meaning. Roll back a conversion by
setting its module back to `async: false` with its reason.
