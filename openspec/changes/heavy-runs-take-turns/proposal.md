## Why

Agents and gates on one laptop ran full suites, `mix prepush`, Molecule scenarios and image
builds at once. Load reached about 12, flakes followed, and each flake cost a rerun. The working
rule is that lines code in parallel, heavy runs take turns, and the full suite runs once on the
final head. Only briefs carried that rule.

The one lock that exists, `LagrangeHost.DockerDisk.one_at_a_time/2` on port 47047, covers five
tests. It has no way to run a command, so an agent reserved it by hand with `lock.py 3000`, a
Python process that listens on the port and sleeps. PID 64173 outlived its work, blocked another
line's Molecule run, and its owner reported the lock released. The lock also says nothing to a
waiter, and `mix host.rehearse` and the `lagrange_browser` container tests do not take it.

Two smaller defects feed the same cost:

- `packages/lagrange_host/test/test_helper.exs` is a bare `ExUnit.start()`, so `mix test` and
  `mix test.affected` there start Molecule and build images. An agent had to run its affected
  tests by hand to avoid that.
- `mix gatehouse.fix` prints a failed fix and exits 0 (`packages/gatehouse/lib/gatehouse/gates.ex:543`).

## What Changes

- `Gatehouse.HeavyRun` replaces `LagrangeHost.DockerDisk`: one lock on the same port, taken by
  `mix prepush`, `mix test.lanes` over the whole tree, each Molecule scenario and each test that
  builds an image. A waiter prints who holds it.
- `mix gatehouse.heavy -- COMMAND` runs a command under the lock, so a hand-run scenario or
  `docker build` holds it for exactly as long as the command runs.
- `:integration_docker` is a tier: a plain `mix test` excludes it in `lagrange_host`, `ops` and
  `lagrange_browser`, `mix test.affected` holds it back, and `prepush`'s tier lanes run it.
- `mix gatehouse.fix` exits non-zero when a fix fails.
- `docs/agents/testing-runs.md` states the order: failing tests, then `mix test.affected`, then
  the cheap gates, and the full suite only on the final head.

## Non-Goals

- Taking the lock in a product's runtime image builds, `BrowserSandbox` and
  `Lagrange.Hosting.FullstackImage`: they run on hosts with no Gatehouse. Their tests take it.
- Stopping a holder's surviving children when the holder dies. The port frees; a lane the holder
  started runs on until it finishes.
- A wait timeout. A waiter waits, and prints its holder each minute.
- Recording passes for `lagrange_host` or `ops`, whose helpers attach no recorder today. A tier
  lane there is due at every push, as its plain lane was.

## Impact

`packages/gatehouse` gains the module and the task. `packages/lagrange_host` loses
`DockerDisk`, gains a test-only `gatehouse` dependency, and `Molecule.run/4` takes a turn unless a
stub runner is passed. `ops/tiers.exs` gives the Docker tier its lanes. `mix test.lanes --full`
no longer runs the Docker tier; `mix test.tiers` does.

## Consumers

Reelsberry and Axonn gain the lock on the next pin, with no change of theirs: their `mix prepush`
takes it, and `mix host.rehearse` takes a turn wherever `gatehouse` is loaded. Neither names
`DockerDisk`. An older pin that still holds port 47047 through `DockerDisk` excludes correctly.
