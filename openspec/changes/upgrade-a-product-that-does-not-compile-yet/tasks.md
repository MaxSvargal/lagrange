## 1. Upgrade

- [ ] 1.1 Expose each upgrader's module renames and apply them as text before the upgraders run
- [ ] 1.2 A test: a product naming `LagrangeWeb.Shell.Router` upgrades across `@web_kit_names` in one run

## 2. Remote rerun

- [ ] 2.1 Pass a step name with a space as one argument to `gatehouse.step` on a remote seat, with a test

## 3. Found on the 217.194.148.240 run

- [ ] 3.1 `gatehouse.install` enables the `gatehouse-openspec` plugin in an umbrella product's `.claude/settings.json` instead of refusing the umbrella, with a test; Axonn and Reelsberry had the entry written by hand
- [ ] 3.2 The loop host's mirror seeding publishes every Lagrange commit a product's `mix.lock` pins, so a lane's `deps.get` resolves through the mirror, with a test; Axonn's pin was pushed by hand as `pin/axonn`
- [ ] 3.3 A worktree whose `deps.get` fails ends the run with that step's error instead of a `CaseClauseError` in `Lagrange.Loop.Runner.start/7`, with a test
- [x] 3.4 `mix host.probe --loop` reports `loop:phx_new` fail on 217.194.148.240 while `mix archive` as `loop` lists `phx_new-1.8.16` and `probe-loop.sh` run alone over ssh reports ok; find the difference in `LagrangeHost.LoopProbe`'s invocation and fix it, with a test
- [ ] 3.5 The loop host's converge puts a clone's local `main` on the mirror's `main` when the mirror moved without a fast-forward, instead of the loop warning that local main diverged and keeping it
- [x] 3.6 `mix host.probe --loop` compares a clone's setup stamp with its lock file, profile and checkout commit, the three fields the loop host role writes, so a clone set up by the last converge is not warned as changed, with a test
