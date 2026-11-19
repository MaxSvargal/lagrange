## 1. Upgrade

- [ ] 1.1 Expose each upgrader's module renames and apply them as text before the upgraders run
- [ ] 1.2 A test: a product naming `LagrangeWeb.Shell.Router` upgrades across `@web_kit_names` in one run

## 2. Remote rerun

- [ ] 2.1 Pass a step name with a space as one argument to `gatehouse.step` on a remote seat, with a test

## 3. Found on the 217.194.148.240 run

- [ ] 3.1 `gatehouse.install` enables the `gatehouse-openspec` plugin in an umbrella product's `.claude/settings.json` instead of refusing the umbrella, with a test; Axonn and Reelsberry had the entry written by hand
- [ ] 3.2 The loop host's mirror seeding publishes every Lagrange commit a product's `mix.lock` pins, so a lane's `deps.get` resolves through the mirror, with a test; Axonn's pin was pushed by hand as `pin/axonn`
- [ ] 3.3 A worktree whose `deps.get` fails ends the run with that step's error instead of a `CaseClauseError` in `Lagrange.Loop.Runner.start/7`, with a test
