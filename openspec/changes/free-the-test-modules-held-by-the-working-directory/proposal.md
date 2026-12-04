## Why

The owner asked (translated) to analyze and improve the speed of the checks and tests. In the durations store of the Lagrange checkout (`.git/lagrange-test-durations`, read 2026-12-04), `packages/lagrange_loop` and `packages/lagrange_host` hold 130 test modules that run `async: false`, 635 s of serial time. A sync module adds its whole time to its lane's wall time; an async one adds its time over the six cases (`testing/FR-1245`). 106 of the 130, 515 s, are serial because the code under test reads the process working directory, which is one per VM:

- `lagrange_host`: `Mix.Tasks.Host.Probe.run/2` reads `root = File.cwd!()` (`packages/lagrange_host/lib/mix/tasks/host.probe.ex:37`), so `HostProbeFixture.probe/4` wraps the task in `File.cd!/2` (`packages/lagrange_host/test/support/host_probe_fixture.ex:185`). Four modules use it: `host_probe_loop_units_test.exs` 45 s, `host_probe_loop_accounts_test.exs` 35 s, `host_probe_loop_rows_test.exs` 15 s and `host_probe_loop_source_test.exs` 3 s. The sibling task `Mix.Tasks.Host.Scenarios.run/2` already takes `root:` from its `deps` (`host.scenarios.ex:29`).
- `lagrange_loop`: 53 modules, 253 s, call `Mix.Tasks.Lagrange.Loop.run/1` inside `File.cd!/2`, among them `staging_test.exs` 32 s, `host_parity_test.exs` 25 s, `steward_repos_test.exs` 19 s, `parked_slot_test.exs` 19 s, `stop_test.exs` 18 s and `cli_build_lock_test.exs` 18 s. The task already reads its root through `cwd/0`, which takes a `:root` from the process context before `File.cwd!/0` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:653`). 15 more modules, 79 s, change directory for other calls.

`lagrange_loop` also reads 40 `hygiene_sync_no_reason` hits against its `test.ceiling` row of 31.

## What Changes

- `Mix.Tasks.Host.Probe.run/2` takes `root:` from its `deps`, as `host.scenarios` does, and `HostProbeFixture.probe/4` passes it instead of changing directory. The four probe modules run `async: true`.
- The `lagrange_loop` modules that change directory only to run the loop task pass the root through the task's existing context instead, and each call under the task that still reads `File.cwd!/0` takes the root it is given. Each module that then passes side by side runs `async: true`.
- A module stays sync, with its reason, when no seam frees it without weakening an assertion.

## Non-Goals

- Changing what any test asserts, or removing a test.
- Changing a task run from a shell: with no `root:` given, each task reads the working directory as today.
- The other sync reasons of these packages: the VM's standard error (`loop_health_test.exs`, `host_idle_test.exs`), shared tables, `PATH`.
- `packages/lagrange_host/test/loop_host_*`, which `cut-the-cost-of-the-slowest-tests` covers.

## Impact

- lagrange_host: `lib/mix/tasks/host.probe.ex`, `test/support/host_probe_fixture.ex`, four test modules.
- lagrange_loop: `lib/mix/tasks/lagrange.loop.ex` and the modules it calls that read `File.cwd!/0` (`lib/lagrange/loop/repo.ex:25` among them), `test/support/loop_case.ex`, and up to 53 test modules.
- `end-every-gate-warning` task 3.2 adds reasons to the same modules' `async: false`; a module this change turns async needs none.

## Metric

MEASURED 2026-12-04 from the durations store: 98 s sync in the four probe modules, 253 s sync in the 53 loop modules, 441 s sync in `lagrange_loop` in all. Target: the probe modules' serial seconds from 98 s to at most 20 s (98 s over six cases is 16 s), and the loop package's sync seconds from 441 s to at most 250 s: about 3 min of serial lane time per full run of the two packages. Falsified if task 3.1 reads either package above its target.
