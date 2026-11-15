## Why

Three gaps from the incidents of 2026-11-04 and 11-05 left a heavy run, or a guess, where a cheaper answer belonged.

- A merge from `main` brought an undefined variable into `roles/platform/tasks/status.yml`. `lagrange_default_slot_table` is referenced where `lagrange_product_item` is unset, outside the per-product loop. Only a five-minute Docker Molecule run of the `cohost` scenario caught it. The precommit checks over the roles are `ansible_lint` (`ops/lib/gates.ex:278`) and the playbook's `--syntax-check` (`rehearse.ex:65`), and neither renders a task with a scenario's vars. Nothing tells a lane rebased on `main` which scenarios its incoming diff touches.
- `mix host.rehearse SCENARIO` reads scenarios only from a product root with `ops/host.exs` (`host.rehearse.ex:37`). Run from the Lagrange checkout, the name falls through to a fixture lookup, so an agent had to fall back to the test harness.
- A test lane that fails retries the failed tests alone once, and one passing retry passes the lane with `flaky, passed on retry` (`lanes.ex:418` to `:437`). A supposed flake was a real race.

## What Changes

- **Roles render in precommit.** A container-free `role_render` step runs `mix host.scenarios render`, which renders every task file and template of each role a Molecule scenario converges, with that scenario's vars, and fails on an undefined variable, naming the scenario, the file, the line and the variable.
- **Role files map to scenarios.** `mix host.scenarios affected RANGE` prints the scenarios whose roles, task files or templates a diff touches. A lane rebased on `main` passes the range it took in and runs those scenarios only.
- **The platform repo rehearses its own scenarios.** `mix host.rehearse SCENARIO` with no `ops/host.exs` in the working directory uses a demo product root the package ships under `priv/demo`, so a package scenario runs from the Lagrange checkout.
- **A failed test is rerun alone before it is called anything.** A lane reruns each failed test alone three times. A test that fails alone in any rerun fails the lane, reported as `fails alone`. A test that passes alone every time is reported as `passes alone` and leaves the step `warned`, not `ok`. The word `flaky` leaves the output.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the role render step, the scenario map, and how a failed test is classified.
- `deployment`: where `mix host.rehearse` finds a scenario's product root.

This change adds to `testing` while `specify-the-core-before-more-tooling` proposes to freeze it. Each requirement here replaces a heavy run an agent had to remember to spend.

## Impact

- `lagrange_host`: a render helper beside `priv/bin/render.sh`, `LagrangeHost.Molecule` (the scenario map), `mix host.scenarios` (new), `mix host.rehearse`, and `priv/demo` (new).
- `gatehouse`: `Gatehouse.Tests.Lanes` retry and its messages.
- `ops/lib/gates.ex`: the `role_render` precommit step.

## Non-Goals

- Running a role's modules. The render step evaluates templates and expressions, never a task.
- Replacing a Molecule scenario. A render pass says a variable exists, not that a converge works.
- Fixing the race behind the supposed flake. That is its own change.
- Retrying a test to make a lane pass. Three passes alone report load, and the step stays `warned`.

## Assumptions

- A scenario's vars are its inventory in `molecule.yml`, its `vars/` files, the vars its `converge.yml` sets, and the role defaults, merged in Ansible's order.
- A task inside an `include_tasks` loop sees its `loop_var` bound to each item of the scenario's list. A task outside it sees no loop variable, which is the case the incident hit.
- `warned` is the outcome `stop-the-gates-reporting-green` adds. Until it lands, `passes alone` fails the step instead.

## Consumers

- Axonn and Reelsberry run `role_render` over their own `ops/ansible/molecule` scenarios through their pin, and take the lane classification through Gatehouse.

Cost: one Python helper under the pinned ansible-core, one precommit step, one task with two verbs, a three-rerun budget per failed test.
Escape hatch: a scenario's `molecule.yml` may list a variable under `lagrange_render_unbound` with a reason, and `GATEHOUSE_ALONE_RERUNS` sets the rerun count.
