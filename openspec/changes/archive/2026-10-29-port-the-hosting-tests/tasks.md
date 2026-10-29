## 1. Test database and support

- [x] 1.1 Give the package's test database the hosting tables. Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH=../../deps mix test` migrates and the DataCase tests pass.
  - Decided 2026-10-29: two test-support migrations under `test/support/migrations/`, generated from the hosting resources with `mix ash_postgres.generate_migrations`, replace `lagrange_kernel/dev/standalone` in the helper's migration paths. `priv/repo/migrations` stays empty: products keep their hosting history.
- [x] 1.2 Start what the ported tests need in the package's test supervisor. Verify: the suite passes with `--include machine_global`.
  - Decided 2026-10-29: the helper starts `Lagrange.TaskSupervisor`, `Lagrange.Hosting.CredentialProbe.Secrets` and `LagrangeTestKit.Shares` (from `test/shares.exs`, which gains a `pg_cluster` share), and points `:sandbox_database` at the run's own container with its superuser config. The `put_env` has a permit in `ops/seams.exs`.
  - Decided 2026-10-29: `lagrange_gen` is a test-only dependency of the package, for `extension_migration_test.exs`.
  - Decided 2026-10-29: `ops/tiers.exs` declares `:integration_caddy`, probed by the Caddy admin socket and run in no lane here. Its six `admin_api_unreachable` tests are excluded wherever no Caddy runs.

## 2. Port the tests

- [x] 2.1 Port axonn's held hosting test files into `packages/lagrange_hosting/test/` as `Lagrange.Hosting.*` modules on `Lagrange.Platform.DataCase`. Verify: default run 310 passed; `--include machine_global` 350 passed, 6 excluded.
  - Decided 2026-10-29: of the 78 held files, 18 already had a package copy and 54 are newly ported.
  - Decided 2026-10-29: the axonn-only helpers are replaced in place. `LagrangeTestKit.Config.with_config/2` and `LagrangeTestKit.Env.with_env/1` are imported where they are used. `fixtures.exs` `compile/1` and `unique/1` are inlined in the two `specify_code_with_contracts_and_examples` tests. `library_boundary_test.exs` and `tenant_id_is_never_an_actor_source_test.exs` scan the package's own `lib` and `test`. `stripe_request_test.exs` pins the one Stripe request site in `lagrange_payments`.
  - Decided 2026-10-29: new permits go in `ops/seams.exs` for `reconcile_schedule_test.exs` (process internals) and `completion_build_wait_test.exs` (polls). `tenant_id_is_never_an_actor_source_test.exs` takes a row in `ops/baselines/rule_tests.tsv`.
- [x] 2.2 Leave product-glue tests in axonn. Verify: no ported file reads an axonn path.
  - Decided 2026-10-29: six files stay whole in axonn, because they read the product's own files:
    - `beam_bundlers_config_test.exs`, `routing/origin_config_test.exs` and `beam_prewarm_config_test.exs` read `config/runtime.exs`.
    - `fullstack_asset_versions_test.exs` reads `docker/Dockerfile.sandbox-fullstack` and `lagrange.exs`.
    - `routing/admin_api_is_never_a_port_test.exs` and `routing/admin_bridge_publishes_no_port_test.exs` read the Caddyfiles and compose files.
  - Decided 2026-10-29: three files were ported in part. The tests that grade product configuration stay in axonn: `reconcile_schedule_test.exs` (its `:prod` and non-`:prod` config describes), `limits_test.exs` (the "shipped configuration" describe) and `given_test.exs` (the `Axonn.TestSupport.CannedResolver` test).
- [x] 2.3 Keep subject keys and list the scenario ids Lagrange's specs lack. Verify: `mix openspec.check` scenario links ok.
  - Decided 2026-10-29: these axonn scenario ids were dropped from test keys, as in `extract-app-hosting` 2.1:
    - agents: `FR-490/S1`, `FR-490/S2`, `FR-491/S1`, `FR-491/S2`.
    - routing: `FR-003/S1`, `FR-031`, `FR-034/S1`–`S3`, `FR-040/S1`, `FR-041/S1`, `FR-042/S1`, `FR-043/S1`, `FR-047/S1`, `FR-049/S1`–`S3`.
    - sandbox: `FR-109/S4`, `FR-109/S5`, `FR-111/S6`, `FR-227/S2`, `FR-229`, `FR-230`, `FR-252/S1`, `FR-252/S2`, `FR-253/S1`, `FR-253/S2`, `FR-257/S2`, `FR-280/S1`.
    - studio: `FR-007/S2`.
  - Decided 2026-10-29: the `sandbox/FR-111/starts-from-the-prebuilt-set` key in `prebuilt_decision_test.exs` is re-keyed to the subject `Lagrange.Hosting.Workers.DeploymentWorker/differing-lock-starts-from-prebuilt-set`.
  - Decided 2026-10-29: moduledocs keep their citations of axonn requirement ids, which no Lagrange spec holds: `agents/FR-310`, `FR-377`, `FR-491`; `routing/FR-003`, `FR-031`, `FR-034`, `FR-035`, `FR-040`–`FR-043`, `FR-047`–`FR-049`; and `sandbox/FR-104`, `FR-109`, `FR-111`, `FR-114`, `FR-115`, `FR-227`, `FR-231`, `FR-238`, `FR-241`, `FR-244`, `FR-247`, `FR-296`. `mix gatehouse.openspec.cited --write` rewrote `ops/baselines/cited_ids.tsv`: agents is now 711, routing 123, sandbox 132 and studio 305.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check` at the root. Verify: both exit 0.
  - Decided 2026-10-29: `mix gatehouse.surface --write` refreshed the `surface.baseline` files of billing, engine, gen, hosting and kernel. Its changes to `lagrange_host` and to other packages' `options.ceiling` files were reverted, because those files belong to other lanes.
