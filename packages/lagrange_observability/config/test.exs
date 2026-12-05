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
    )

# The access matrix seeds a cell's rows through the engine's example flows, which need a glue.
config :lagrange_engine, Lagrange.Engine.Test, glue: Lagrange.Engine.Test.PlatformGlue

# `prune` removes the rows older than a cutoff, so a call on the cell's one fresh row answers
# `:not_found`; the cell is not a fact about access (see the draft
# `make-the-derived-suites-pass-the-domains-the-platform-drops`).
# `StateEvent` forbids every caller (`forbid_if(always())`) and has no read an actor may run, so the
# matrix cannot read its rows to show a refused call changed none (red since 629aa1c562); the
# policy refuses before any change, and the refusals stay in `test/access.matrix`.
config :lagrange_test_kit, LagrangeTestKit,
  matrix_skip: [
    {Lagrange.Observability.Event, :prune},
    {Lagrange.Observability.Rollup, :prune},
    {Lagrange.Observability.StateEvent, :append},
    {Lagrange.Observability.StateEvent, :history},
    {Lagrange.Observability.StateEvent, :since}
  ]

# An action the kit cannot build fails the run unless named here (kit-verify-1201 F7).
config :lagrange_test_kit, LagrangeTestKit,
  domain_skip: [
    {{Lagrange.Observability.Rollup, :prune_expired},
     "a generic action of the :prune schedule with no tenant, policy or transition to derive; " <>
       "rollup_reporter_test.exs runs the :prune it calls, nothing runs prune_expired itself yet"},
    {{Lagrange.Observability.Event, :prune_expired},
     "a generic action of the :prune schedule with no tenant, policy or transition to derive; " <>
       "nothing runs it or the :prune it calls yet (report-what-the-kit-could-not-check)"}
  ]

config :lagrange_test_kit, inventory: :gate
