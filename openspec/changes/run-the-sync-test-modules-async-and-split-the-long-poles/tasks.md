## 0. Baseline

- [ ] 0.1 {no-behavior: measurement} Before any conversion, while `uptime` reads a load under 12, run `mix test` in packages/gatehouse, packages/lagrange_kernel and packages/lagrange_gen, and `mix test test/test_kit_build_test.exs` in ops, and record each "Finished in" line (async and sync seconds) and the load with `MEASURED <date>` in `docs/agents/measurements.md`. Verify the four lines are there. {tokens: 15000}

## 1. Scoped gatehouse seams (`testing/FR-1333`)

- [x] 1.1 Write `testing/FR-1333/S1` to `S4` first in `packages/gatehouse/test/gatehouse/config_scoped_test.exs` (`async: true`); red with no `Gatehouse.Config.put_scoped/2`. Then add `put_scoped/2`, `lend/1` and the walk of design D1 to `Gatehouse.Config`. Verify S1 to S4 and the existing `Gatehouse.Config` callers' tests (`mix test test/gatehouse/config_scoped_test.exs test/gatehouse/environment_test.exs test/gatehouse/gate_preflight_test.exs`). Oracle: a walk that skips `$callers` makes S1's `Task` read the node value; a holder that never drops lent rows leaves an entry in S3. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/config.ex -- the walk drops `$callers` (a `Task` still names the test in `$ancestors`, so the oracle's reader is the S3 carrier, which names its owner in `$callers` only)
  Caught-by: packages/gatehouse/test/gatehouse/config_scoped_test.exs:108 -- "a scope ends with its test" reads :node where :scoped was set
  Fault-injection: packages/gatehouse/lib/gatehouse/config.ex -- the holder keeps an owner's lent rows on its `:DOWN`
  Caught-by: packages/gatehouse/test/gatehouse/config_scoped_test.exs:116 -- "a scope ends with its test" finds the {borrower, owner} row after the owner ended

## 2. One port allocator (`testing/FR-1334`)

- [x] 2.1 Write `testing/FR-1334/S1` and `S2` first in `packages/gatehouse/test/gatehouse/ports_test.exs`; S1 red on the base's random probe within `--repeat-until-failure 20`. Then give `Gatehouse.Ports.free_block/1` the per-node counter of design D2. Verify S1 and S2 and every caller of `free_block/1` (`git grep -l free_block packages/gatehouse/test`). Oracle: a counter read and then written in two steps hands two callers one block in S1. {tokens: 25000}
  Fault-injection: packages/gatehouse/test/support/ports.exs -- `claim/1` reads the counter, yields, then writes it (two steps in place of one `add_get`)
  Caught-by: packages/gatehouse/test/gatehouse/ports_test.exs:36 -- "concurrent callers get disjoint blocks" reads 138 distinct ports of 150 (the base's random probe: 149 of 150 within 50 runs)
  Fault-injection: packages/gatehouse/test/support/ports.exs -- `free_block/1` hands out its block without checking the probes
  Caught-by: packages/gatehouse/test/gatehouse/ports_test.exs:48 -- "a taken port is skipped" gets a block holding the listened port

## 3. gatehouse conversions, by measured sync seconds

- [x] 3.1 After 1.1 and 2.1, convert `heavy_run_test`, `heavy_wait_test` and `precommit_offload_test` (179 s) by the recipe of design D3. Verify the three together under `--repeat-until-failure 20` at a load under 12, then the whole gatehouse suite. Oracle: the heavy-run port taken by a probe of its own instead of `free_block/1` makes two of the three bind one port under repetition. {tokens: 60000}
  Decision: every derived port of a `GATEHOUSE_HEAVY_PORT` (queue lock 31 under, gate slots 100 under and their light slots, seats, turns and machine slots above) comes from one block, `Gatehouse.Ports.heavy_port/0`; the base's `free_block(1) + 100` and `free_block(4) + 2` left most of them outside the block. Every global the three set is in a child VM's script.
  Fault-injection: packages/gatehouse/test/support/ports.exs -- `heavy_port/0` answers every caller with the port its first probe found
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_test.exs:242 -- "testing/FR-935/S3 SIGKILL of the holder frees the lock while its command lives on" (and :360, "testing/FR-935/S6 mix test.lanes waits"), in one run of the three
  Pending: the 20-run proof and the whole suite wait for a load under 12 (36 to 58 at commit, `uptime`); the three passed once together (35 tests, 131 s).
- [x] 3.2 After 3.1, convert `gate_slot_test`, `heavy_queue_test`, `gates_base_refresh_test`, `heavy_order_test` and `heavy_run_turns_test` (72 s) the same way. Verify as in 3.1. Oracle: `:heavy_port` set with `put_override/2` instead of `put_scoped/2` gives one module the other's seats under repetition. {tokens: 50000}
  Decision: the five set no `:heavy_port` in their own VM; each hands `GATEHOUSE_HEAVY_PORT` to a child VM, so the shared seat a global override would give is injected at `heavy_port/0`, the one place the port comes from. `gate_slot_test` S5 checks the waiter's ticket before the second waiter boots and its lane waits 5 s, not 1 s, before it moves: under load the second boot outlasted the 1 s and the ticket was gone when read.
  Fault-injection: packages/gatehouse/test/support/ports.exs -- `heavy_port/0` answers every caller with the port its first probe found
  Caught-by: packages/gatehouse/test/gatehouse/heavy_queue_test.exs:17 -- "testing/FR-1239/S1 runs queued behind a held seat start in the order they were enqueued" (and heavy_order_test.exs:150, heavy_run_turns_test.exs:146, :202, :263, gates_base_refresh_test.exs:170, :187), in one run of the nine modules of 3.2 and 3.3
  Pending: the 20-run proof and the whole suite wait for a load under 12 (37 to 72, `uptime`); the five passed once together (34 of 35 before the S5 fix), and `gate_slot_test` with the four of 3.3 passed once (33 tests, 78 s).
- [x] 3.3 After 3.2, convert `heavy_cancel_test`, `host_heavy_seat_test`, `heavy_reboot_test` and `heavy_run_disk_test` (26 s). Verify as in 3.1. Oracle: as in 3.2. {tokens: 35000}
  Decision: `host_heavy_seat_test` keeps its host bound on `free_block(4) + 2`, which only the host seat reads; `heavy_run_disk_test` drops its own probe of port 0 for `heavy_port/0`.
  Fault-injection: packages/gatehouse/test/support/ports.exs -- `heavy_port/0` answers every caller with the port its first probe found
  Caught-by: packages/gatehouse/test/gatehouse/host_heavy_seat_test.exs:98 -- "testing/FR-1231/S1 a second product's run waits for the one host seat and names its holder" (and :113, :134, :149, heavy_cancel_test.exs:14, :36, heavy_reboot_test.exs:41), in the same run
  Pending: the 20-run proof and the whole suite wait for a load under 12 (37 to 72, `uptime`).
- [ ] 3.4 After 1.1, convert the modules serial for the gate root, the base or a reading (`gates_since_test`, `environment_test`, `gate_preflight_test`, `gatehouse_lanes_prune_test`, `first_red_test`, `reach_replay_test`, `source_rules/telemetry_test` and every other module whose `# Sync:` names the root, the base or a reading; about 50 s). `File.cd!` gives way to the `:root` seam or a `cd:` option. Verify as in 3.1. Oracle: a module left on `with_override/3` reads its neighbour's root under repetition. {tokens: 60000}
- [ ] 3.5 After 3.4, try `tests/lanes_test` and `tests/lanes_alone_test` (55 s) without a runner edit (design D7). Verify as in 3.1; a module that needs a runner option stays serial with a `# Sync:` reason naming the option, and joins 3.7. Oracle: a test that reads its shell lines from `Mix.Shell.Process.flush/0` instead of its own mailbox reads a neighbour's lines. {tokens: 40000}
- [ ] 3.6 After 3.1 to 3.5, read every gatehouse module still `async: false`, convert each whose reason a seam of 1.1 or 2.1 covers, keep the rest with a one-line reason, and write the `sync` row of `packages/gatehouse/test.ceiling` at the count `Gatehouse.Tests.SuiteChecks.counts/1` reads. Verify the count is at most 24 and the suite check reports no finding. Oracle: a ceiling row above the count is refused by the ceilings check. {tokens: 50000}
- [ ] 3.7 After `lane/test-lanes-fast` and `lane/merge-small-test-items` land, add the slot pool as an option of `Gatehouse.Tests.Lanes.run/3` on the merged runner and convert `tests/repeat_pool_test` and `tests/repeat_test` (18 s), and any module 3.5 left. Verify as in 3.1 and the lane runner tests. Oracle: a run that still reads the registered pool when given one takes slots from its neighbour's pool. {depends on both lanes landing} {tokens: 45000}

## 4. lagrange_gen (`testing/FR-1335`)

- [x] 4.1 Write `testing/FR-1335/S1` to `S3` first in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_scoped_test.exs` (`async: true`) over stub `mix` scripts; red on the base, where the task reads `"."`. Then give `Mix.Tasks.Lagrange.Upgrade` the `run/2` entry of design D4. Verify S1 to S3 and the seven upgrade test modules as they are. Oracle: a spawned command started without `cd: root` upgrades the node's working directory in S1; a child env built from `System.get_env/1` gives the neighbour's stub the checkout in S3. {tokens: 60000}
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- the step port opened without `cd: root()` (the pin is written in-process, so the stub's logged directory is the reader, in S2 and S3 rather than S1)
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_scoped_test.exs:154 -- "a declared stub runs for its test only" logs packages/lagrange_gen in place of the product (and :180)
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- `child_env/0` reads `System.get_env/1`, so the declared PATH and LAGRANGE_PATH never reach the steps
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_scoped_test.exs:162 -- "a declared variable reaches only its own test's commands" exits {:shutdown, 1}: the upgrade runs the node's real `mix`, as in every scenario
- [x] 4.2 After 4.1, convert `lagrange_upgrade_deadline_test`, `_pushed_ref_test`, `_exit_test`, `_root_pin_test`, `_linked_deps_test`, `lagrange_upgrade_test` and `_dry_run_test` (44 s) to `run/2` with `with_env/1`, no `File.cd!`, no `System.put_env/2`, no `Mix.shell/1` swap. Verify as in 3.1. Oracle: one module left on `File.cd!` makes a neighbour upgrade the wrong product under repetition. {tokens: 60000}
  Fault-injection: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_root_pin_test.exs -- left on `File.cd!` (the base module, made `async: true`); with absolute roots `run/2` no longer reads the node's directory, so the neighbour that notices is the one that checks it
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_scoped_test.exs:134 -- "two async upgrades keep to their own products" finds the node in the root_pin product's directory, on run 10 of `--repeat-until-failure 12`
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- the impact rows' files made relative to the root without expanding the cwd-relative paths `LagrangeGen.UpgradeImpact.rows/3` returns (the 4.1 code, found by this conversion)
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_dry_run_test.exs:124 -- "a dry run names a dropped function, the two files calling it and no upgrader" prints tmp/.../product/lib/product/a.ex (and :148)
- [x] 4.3 After 4.2, read the gen modules still `async: false`, convert each a seam covers, keep the rest with a one-line reason, and write the `sync` row of `packages/lagrange_gen/test.ceiling` at its count. Verify the count is at most 4. Oracle: as in 3.6. {tokens: 20000}
  Decision: `package_split_test` only reads, and becomes `async: true`; `lagrange_lessons_test` takes the `:shell` option `Mix.Tasks.Lagrange.Lessons.run/2` now reads (as D4 gives the upgrade); `atom_source_test` checks that its own names stay uncreated with `String.to_existing_atom/1` in place of the node's atom count; `lagrange_gen_upgrade_test` keeps `node_cwd` (Igniter). The count is 1.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex -- `run/2` ignores `:shell` and prints through `Mix.shell/0`
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_lessons_test.exs:45 -- "three journal rows are promoted and drafted" receives no shell line (and :76, :90, :118)
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen.ex -- `atom_source/1` creates the atom it writes
  Caught-by: packages/lagrange_gen/test/lagrange_gen/atom_source_test.exs:40 -- "an atom that does not exist yet stays uncreated" finds the name an existing atom
  Fault-injection: packages/lagrange_gen/test.ceiling -- the `sync` row at 0, below the count (the ceilings check refuses a count over its row; a row above the count is the target test of 7.1)
  Caught-by: packages/gatehouse/lib/gatehouse/tests/suite_checks.ex:210 -- `over/2` reports "lagrange_gen: sync 1 > 0"

## 5. lagrange_kernel (design D5)

- [ ] 5.1 Read the 63 kernel serial modules, list each with its reason and its measured seconds, and convert, in order of seconds, every module whose reason `LagrangeTestKit.Config.with_config/2` or `LagrangeTestKit.Env.with_env/1` covers; the `shared_sandbox` and Igniter modules keep their reasons (design D6). Verify as in 3.1 and the count at most 55. If fewer modules convert safely, stop at the count reached and write a spec change request for the target of `testing/FR-1336`. Oracle: a converted module that still writes the node's app env changes a neighbour's reading under repetition. {tokens: 60000}

## 6. Long poles (`testing/FR-1337`, `testing/FR-1338`)

- [ ] 6.1 Write `testing/FR-1337/S3` and `testing/FR-1338/S1` first in `ops/test/long_pole_split_test.exs`; red on the base's single modules. Then split `ops/test/test_kit_build_test.exs` into the production module and `ops/test/test_kit_reaches_the_test_build_test.exs` (design D8), each `async: true`, keeping every assertion of the base test. Verify S1 to S3 of `testing/FR-1337`. Oracle: a production module that also compiles in test, or one that asserts only `File.dir?` and drops the kit beam check, fails S3 or S1. {tokens: 40000}
- [ ] 6.2 After 6.1, write `testing/FR-1338/S2` first in `packages/gatehouse/test/gatehouse/tests/lanes_one_compile_side_by_side_test.exs`, then move the fixture and the run loop to a helper under `packages/gatehouse/test/support` and split the 20 runs into four `async: true` modules of five (design D9); S4 stays in `lanes_one_compile_test.exs`. Verify `testing/FR-1338/S1` and `S2` and `testing/FR-1229/S3` and `S4`, then the split modules under `--repeat-until-failure 20` at a load under 12. Oracle: a module that runs four of its five runs fails S1; a shard prefix shared by both runs fails S2. {tokens: 50000}

## 7. Targets

- [ ] 7.1 After 3.6, 4.3 and 5.1, write `testing/FR-1336/S1` and `S2` in `ops/test/serial_targets_test.exs`. Verify both pass. Oracle: a gatehouse `sync` row one above its count fails S1; S2 over a copy where one converted module turns back to `async: false` reports the overflow. {tokens: 20000}
- [ ] 7.2 {no-behavior: measurement} After 6.2 and 7.1, repeat the runs of 0.1 at a load under 12 and record the "Finished in" lines beside the baseline with `MEASURED <date>` in `docs/agents/measurements.md`; compare each package's sync seconds with the target of proposal.md, Metric, and name any package that misses it with the modules that bound it. {tokens: 15000}

## 8. Gates

- [ ] 8.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-the-sync-test-modules-async-and-split-the-long-poles --strict`. Verify each exits 0. {tokens: 15000}
