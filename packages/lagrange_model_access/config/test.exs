import Config

# The data options of the suite's start (`testing/FR-1636`): `LagrangeTestKit.start_platform/1` reads
# them, and mounts the derived suites of every domain of `ash_domains` unless `derived: false` says no.
config :lagrange_test_kit, LagrangeTestKit,
  migrations:
    Enum.map(
      ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
         lagrange_model_access/priv/repo lagrange_engine/priv/repo lagrange_observability/priv/repo
         lagrange_kernel/dev/standalone lagrange_kernel/test/support),
      &Path.expand("../../#{&1}/migrations", __DIR__)
    ),
  objects: {:lagrange_storage, Lagrange.Storage.Objects},
  oban: [queues: [commands: 1]],
  tiers: [:integration_cli]
