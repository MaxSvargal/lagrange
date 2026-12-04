## Why

On 2026-11-23 every core-stream task gate of the RESHER loop on dev1 parked with "the gate failed and named no step, a harness fault", and the loop held stream `core` at its park ceiling. The gates were not harness faults. Each one named the tests that failed: the log of run `efca5434` (`/home/dev1/loops/_loop/gates/efca5434-precommit-a7391e4.log`) ends with `fails alone: test/support/fixtures/registry_test.exs:86 ..., test/suite/serial_reasons_test.exs:20 ..., test/suite/serial_reasons_test.exs:16` and `priv/static/assets/: a test wrote it into the checkout; build under System.tmp_dir!/0`. The first three are the task's own diff failing guards that are right (a new company resource with no fixture registry row, a new serial test module with no reason and over the `sync` ceiling): a coder fixes them in one turn once it is told. The loop never told it.

The cause is the format of a check seat's output. A routed precommit runs on a seat as the product's own `mix precommit` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:850`), not as `mix gatehouse.run precommit --json`, so RESHER's alias ends with the suite runner's `Mix.raise` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:885`, its `fails alone:` line from `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1086` and its unclean lines from `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1446`) and carries no JSON step line and no summary line. `Lagrange.Loop.Gate.parse/2` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:437`) reads the seat's output (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:284`), finds no step, matches no summary (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:26`) and no compile failure, and ends `environment: :harness` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:494`). The runner parks on any environment (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2185`) with the harness ask (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2356`).

The approved `coding-loop/FR-796` (`retry-a-run-parked-on-a-machine-fault`, task 4.1 open) turns such an output into `:seat_output` and runs the whole precommit again on the local host. That keeps the coder waiting for a second full run (the suite took 1908 s on the seat for `efca5434`), on a workstation whose load ceiling held most local precommits that day, to learn what the first output already said.

## What Changes

- **A suite red names its failing tests (`coding-loop/FR-811`).** With no step line and no summary line, `Gate.parse/2` reads the suite runner's own red before a compile failure, `:seat_output` or `:harness`: each `FILE:LINE` of the `fails alone:` line, or with none each numbered ExUnit failure block, is an agent-owned finding of step `test` with file, line and the printed failure. The runner sends it to the coder as a repair, with no park and no local rerun.
- **An unclean checkout is a finding (`coding-loop/FR-812`).** Each `PATH: a test wrote it into the checkout` or `PATH: links back into the checkout` line under `the lanes left the machine or checkout unclean:` is an agent-owned finding of step `test` with file `PATH`.

## Non-Goals

- Running the seat's precommit as `mix gatehouse.run precommit --json`: the seat runs the product's gate as the product defines it, and step lines would still not name the tests the suite step found; this change reads what the suite prints.
- The local rerun of an output that names nothing (`coding-loop/FR-796`): kept for every output this change does not name.
- The RESHER tests and the asset build themselves: fixed in RESHER on `land/redmain-1123`.
- The tests' own causes. The `pdf_test.exs` and `facsimile_test.exs` reds of change 15 are its ChromicPDF options: Chrome starts with its sandbox, and a host that sets `kernel.apparmor_restrict_unprivileged_userns = 1` (dev1 and its seats) aborts it with `No usable sandbox!`. A coder told the failing test and its block fixes that in its branch; this change only tells it.
- Test timeouts on a host past its load ceiling: RESHER change `218-scale-test-waits-by-host-load` and the Lagrange change `scale-test-waits-by-the-host-load` (`testing/FR-1484`).

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-811` and `coding-loop/FR-812`, the gate's reading of a suite red and of an unclean checkout in output that holds no step and no summary line.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`: `unnamed/1` gains the suite red and unclean readers ahead of the compile and harness branches.
- `packages/lagrange_loop/test/lagrange/loop/gate_suite_red_test.exs` and fixtures under `packages/lagrange_loop/test/fixtures/loop/gates/`.
- Every product whose `mix precommit` alias ends in the gatehouse suite runner: its seat reds reach the coder.
