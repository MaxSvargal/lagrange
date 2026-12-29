## 1. The installed server (`testing/FR-12209`)

- [x] 1.1 Write `testing/FR-12209/S1` to `S4` first in a new `packages/lagrange_test_kit/test/lagrange_test_kit/native_server_test.exs`, then add `LagrangeTestKit.NativeServer` and its use in `LagrangeTestKit.Database.open/3`, `close/1` and `unavailable/0` as design.md Decisions 1 to 6 describe. Rung: `case`. Verify the four scenarios with Docker off, and the test kit and kernel suites with no server named. Oracle: a search that takes any installed version passes S1 where the version fits and fails S4; a server with the machine's time zone fails S1. {tier: standard}
  Verify: on macOS with Docker off and no server named, `mix test` in packages/lagrange_test_kit, 314 passed, 13 held back by their tier; `mix test` in packages/lagrange_kernel, 1306 of 1314 passed. The 8 are Igniter tests that find no file below a hidden directory, this checkout's; the same tests pass in a copy outside one.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/native_server.ex -- `bin/2` took any major version; the time zone setting dropped; the idle watch stopped nothing; `stop/2` left the directory
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/native_server_test.exs -- "binaries of another major version are not used"; "two runs share one installed server that keeps UTC"; "an idle server stops and removes its directory"; "a run's own server goes with the run", in that order

## 2. The object store tests

- [x] 2.1 Tag `garage_sse_c_test.exs` and `examples/objects_env_test.exs` of the test kit `integration_docker`, the tier the kit probes with `docker info`. Verify that a plain `mix test` of the test kit holds them back with Docker off. {tier: standard}
  {no-behavior: a tier tag; the tests are unchanged}
  Verify: `mix test` in packages/lagrange_test_kit with Docker off, 13 excluded, the four among them; not run with Docker on.

## 3. Documentation

- [x] 3.1 Name the installed PostgreSQL beside Docker in `docs/agents/testing-runs.md`, the kernel's getting-started guide, the starter's README and the test kit's changelog. Verify `mix gatehouse.openspec.check` and the starter's golden test. {tier: standard}
  {no-behavior: documentation}
  Verify: `mix test test/lagrange/platform_starter_output_test.exs` in packages/lagrange_kernel passed.
