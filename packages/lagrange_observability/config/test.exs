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
  oban: [queues: [commands: 1]]

# The access matrix seeds a cell's rows through the engine's example flows, which need a glue.
config :lagrange_engine, Lagrange.Engine.Test, glue: Lagrange.Engine.Test.PlatformGlue

# `prune` removes the rows older than a cutoff, so a call on the cell's one fresh row answers
# `:not_found`; the cell is not a fact about access (see the draft
# `make-the-derived-suites-pass-the-domains-the-platform-drops`).
config :lagrange_test_kit, LagrangeTestKit, matrix_skip: [{Lagrange.Observability.Rollup, :prune}]

config :lagrange_test_kit, inventory: :gate
