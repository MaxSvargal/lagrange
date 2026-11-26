## 1. Loader (`platform/FR-337`)

- [x] 1.1 Write `platform/FR-337/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/dotenv_test.exs`, reading the env file with `Config.Reader` against a tmp project, red on the base. Then move the file reading into a kernel function, call it from `priv/config/dotenv.exs` outside `:test` and `:prod`, and keep `platform/FR-227/S1` green. Oracle: loading in `:test` keeps S1 red. {tokens: 40000}
  Verify: `mix test test/lagrange/dotenv_test.exs` from packages/lagrange_kernel passes, red on the base.
  Fault-injection: the `:test` guard removed from the env file
  Caught-by: platform/FR-337/S1

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
