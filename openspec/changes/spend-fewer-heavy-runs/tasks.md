## 1. Ship now

- [x] 1.1 Ship `priv/demo` and make `mix host.rehearse NAME` use it with no `ops/host.exs` in the working directory; verify `deployment/FR-226/S1` to `S3` with a stub runner; oracle: on `main` S1 runs the fixture path and fails on a missing fixture.
  As built: `priv/demo/ops/ansible` links the package's `tools.pin` and `requirements.yml`, since the `cohost` converge copies `$LAGRANGE_REPO_ROOT/ops/ansible/requirements.yml`; links keep the demo root on the package's pins. `LagrangeHost.demo_root/0` names it. `mix host.rehearse` takes `run/2` deps (`:root`, `:fixture`, and `LagrangeHost.Molecule.run/4`'s `:runner`, `:state`, `:port`, `:image_dir`). The S1 stub refuses the collections install, so no stamp lands in the package's own tree; S1 asserts the scenario's container and the install against the package's `ansible` directory.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.rehearse.ex -- the scenario lookup skipped when the root is the demo root, so the name falls through to the fixture path as on `main`
  Caught-by: packages/lagrange_host/test/host_rehearse_demo_root_test.exs -- "deployment/FR-226/S1 a package scenario runs from a checkout without ops/host.exs"
- [ ] 1.2 Move the package's scenario tests onto `priv/demo`; verify by `mix test --only integration_docker` listing the same tests, not by running them.
- [x] 1.3 Replace the lane's single retry with D4's reruns and verdicts; verify `testing/FR-1006/S1` to `S4` with fixture test files that fail always, fail under load, and pass; oracle: on `main` S1's always failing file reported once as passing on retry fails, and S2's prints `flaky`.
  As built: each failed test, and each file whose `setup_all` failed, reruns alone through `Gatehouse.Tests.Lanes.alone_commands/3`, one command per test. `warned` has landed (`stop-the-gates-reporting-green`), so `Lanes.run/3` returns `{:warned, detail}` naming each test that passes alone, and the `affected` step reads it as `warned`. A lane held back by such a failure still starts. The S1 fixture fails on its first and third run, so its first rerun passes and its second fails, as the scenario states. `Lanes.run/3` reads `GATEHOUSE_ALONE_RERUNS` once, through `alone_reruns/1`, and takes `alone_reruns:`; S3 passes `"5"` through that parser, so no test writes the node's environment.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the rerun range `1..reruns` replaced with `1..1`, a single retry as on `main`
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_alone_test.exs -- "testing/FR-1006/S1 a test that fails on its second rerun alone fails the lane"

## 2. Render

- [ ] 2.1 Add the render helper beside `priv/bin/render.sh` and `mix host.scenarios render`; verify `testing/FR-1004/S1` to `S4` with a fixture role and scenario; oracle: S1's fixture, a name used outside its loop, passes `ansible_lint` and `--syntax-check` on `main`.
- [ ] 2.2 Run `mix host.scenarios render` over every scenario on `main`; fix or list each name it reports; verify the run exits 0 and each listed name has a reason.
- [ ] 2.3 Add the `role_render` step to `ops/lib/gates.ex`; verify by `mix precommit` naming it; oracle: a fixture undefined name fails it.

## 3. Map

- [x] 3.1 Add `LagrangeHost.Molecule.reaches/3` and `mix host.scenarios affected RANGE`; verify `testing/FR-1005/S1` to `S3` with a fixture tree and a two-commit range; oracle: a role added to `converge.yml` by `include_role` only is still reached.
  As built: `LagrangeHost.Molecule.Reach` reads every YAML file of the scenario's folder, since `cohost` converges through `steps/*.yml` playbooks and not through `converge.yml`. A reached role's tasks, handlers and `meta/main.yml` are read the same way. A role included as `"{{ item }}"` over `lagrange_role_parts.KIND` reaches the parts a `roles.exs` registers for KIND, as `confinement` and `databases` include them. Any other templated name, as `default`'s `LAGRANGE_ROLE`, or an unreadable file reaches every role. A file in a scenario's own folder names that scenario alone. With no `ops/host.exs`, only the packages' scenarios count, so a lane in the Lagrange checkout can run it.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/molecule/reach.ex -- replaced the `meta/main.{yml,yaml}` wildcard in `role_files/1` with `[]`, so a role's dependencies are not read
  Caught-by: packages/lagrange_host/test/host_scenarios_affected_test.exs -- "testing/FR-1005/S2 a role listed in meta/main.yml names the scenario of the depending role"
