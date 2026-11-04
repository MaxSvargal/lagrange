## Context

A role's tasks and templates meet a scenario's vars only inside a converge. The precommit checks over the Ansible tree stop short of that. `ansible_lint` (`ops/lib/gates.ex:278`) reads task structure, and the rehearsal's `--syntax-check` (`rehearse.ex:65`) parses the playbook. Neither evaluates an expression, so an undefined variable waits for a Molecule run.

`LagrangeHost.Molecule` already knows every scenario. `scenarios/2` lists the product's and each package's (`molecule.ex:30`), and `homes/2` names where they live (`molecule.ex:85`). It does not know which role files a scenario reaches.

`mix host.rehearse NAME` looks for a scenario only when the working directory holds `ops/host.exs` (`host.rehearse.ex:37`). Otherwise the name goes to `LagrangeHost.Rehearse.fixture/1`, which reads `test/fixtures`. The scenario tests build a two-file product root in a temporary directory (`host_cohost_molecule_test.exs`, `ops/host.exs` plus `ops/ansible/tools.pin`).

`Gatehouse.Tests.Lanes` retries up to ten failed tests alone, once, and returns 0 when every retry passes (`lanes.ex:418` to `:440`). `testing/FR-079` already separates a failure that reproduces under its seed from one that does not, for the suite checks.

## Goals / Non-Goals

**Goals:**
- An undefined variable in a role fails precommit in seconds, with no container.
- A rebased lane knows which scenarios its incoming diff reaches.
- A package scenario rehearses from the Lagrange checkout.
- A failed test is called a bug or load, never a flake.

**Non-Goals:** the proposal's list.

## Decisions

### D1. Render with Ansible's own templar, not a second parser

`mix host.scenarios render [NAME]` runs one Python helper under the ansible-core that `priv/bin/render.sh` pins, through `uvx`. For each scenario it builds the vars Ansible would see. These are the inventory in `molecule.yml`, the scenario's `vars/` files, the vars `converge.yml` sets, and each role's defaults and vars. It then walks each role the scenario converges.

For each task the helper renders `when` first. A false `when` skips the task. Otherwise it renders every string field of the task and every template the task names, with `StrictUndefined`. An undefined name fails with the scenario, the file, the line and the name.

Two kinds of name are bound to a placeholder that renders, never to a value. A name a task earlier in the role sets through `register` or `set_fact` is one. A host fact is the other. An expression that tests such a name is not evaluated further. A task inside an `include_tasks` loop runs once per item with its `loop_var` bound. A task outside it sees no loop variable. That is the incident's case.

Alternatives rejected:
- `ansible-playbook --check` against a local connection runs modules and needs the host's paths.
- Molecule's `syntax` action parses and renders nothing.
- A Jinja walker in Elixir would be a second implementation of Ansible's variable precedence.

### D2. The scenario map is derived, never declared

`LagrangeHost.Molecule.reaches/3` reads a scenario's `converge.yml` and returns the role directories it reaches. It follows `roles:`, `include_role`, `import_role` and `meta/main.yml` dependencies. A file under a reached role maps to the scenario. A file under the Ansible tree that sits under no role maps to every scenario. That covers `group_vars`, `library` and `filter_plugins`.

`mix host.scenarios affected RANGE` runs `git diff --name-only RANGE` and prints the scenarios, one per line. A lane rebased onto `main` passes the old base and the new one, `OLD..NEW`. A declared map in config was rejected because it drifts from `converge.yml` the day a role is added.

### D3. The package ships its demo root

`priv/demo` holds `ops/host.exs` (`release: "demo"`) and `ops/ansible/tools.pin`, the two files the scenario tests write today. When the working directory has no `ops/host.exs`, `mix host.rehearse NAME` loads that root and looks the name up as a scenario. The package's scenario tests use the same root instead of writing their own. A fixture name still falls through to `Rehearse.fixture/1` as today.

### D4. Rerun alone, then name the outcome

A lane with failed tests reruns each failed test file alone, by itself, up to `GATEHOUSE_ALONE_RERUNS` times (default 3). The rerun stops at the first failure.

- A test that fails in any rerun is `fails alone`. The lane returns the run's status, and the summary names the test.
- A test that passes every rerun is `passes alone`. The lane's step is `warned`, and the summary names the test and says it failed under load.
- Above ten failed tests, or when a module's file is not found, the lane does not rerun, as today.

`warned` comes from `stop-the-gates-reporting-green`. Until it lands, `passes alone` fails the step, because a pass that hides a race is the incident. The label `flaky` is removed from the output.

## Enforcement

- `testing/FR-1004`: the `role_render` precommit step in `ops/lib/gates.ex`, and the same task in each product's gate.
- `testing/FR-1005`: `mix host.scenarios affected`, run by a lane after a rebase.
- `testing/FR-1006`: `Gatehouse.Tests.Lanes`, on every lane run.
- `deployment/FR-226`: `mix host.rehearse`, with the package's scenario tests on the same root.

## Reuse record

- `priv/bin/render.sh` and its ansible-core pin give D1 its interpreter. D1 adds one helper beside it.
- `LagrangeHost.Molecule.scenarios/2` and `homes/2` give D2 the scenario list. D2 adds one function.
- The cohost test's two-file root becomes D3's `priv/demo`.
- The lane's retry and `testing/FR-079`'s seeded rerun give D4 its rerun. D4 changes the count and the verdict, not the mechanism.

## Risks / Trade-offs

- A task that sets a name in a way D1 does not track renders a false failure. The `lagrange_render_unbound` list in `molecule.yml` takes the name with a reason, and the step prints each listed name.
- D1 renders `when` with placeholders for registered names, so a branch guarded by a registered result is rendered both ways. That can report a name the converge never reaches. The same list covers it.
- Three reruns add time to a red lane only. A green lane pays nothing.

## Migration Plan

D3 and D4 ship first, since each is one module. D1 ships with a run over every package scenario on `main`. Any name it reports is fixed or listed before the step joins precommit. D2 follows D1, sharing its reading of `converge.yml`.

## Open Questions

- The incident's `status.yml` line is not on `origin/main` at `2c388bc2` or at the cohost lane tip. D1's first run over the scenarios on `main` shows whether a similar line remains.
