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
  tiers: [:integration_cli]

# The fields the derived suites draw from the models port, not from their type: a tier's model and
# provider, a plan cap's effort (`verification/FR-017`).
config :lagrange_engine, Lagrange.Examples, fields: Lagrange.ModelAccess.TestSupport.ExampleFields

# Another tenant's empty read that the row's own member cannot show non-empty proves nothing
# (found by kit-1201b's same-tenant control): these reads select by an argument a generated input
# cannot match to the seeded row (`tenant_ref` and `provider`, `provider` and `job_ref`) or by a
# poll time the seeded row has not reached, so even the row's own member reads nothing. `by_ref`
# and `overdue` also bypass multitenancy, so their isolation rests on their policies alone; the
# access matrix pins those.
config :lagrange_test_kit, LagrangeTestKit,
  domain_skip: [
    {{Lagrange.ModelAccess.Credential, :funding_for, :another_tenant},
     "selects by a tenant_ref and provider argument no generated input matches to the seeded row"},
    {{Lagrange.ModelAccess.Credential, :any_status_for, :another_tenant},
     "selects by a tenant_ref and provider argument no generated input matches to the seeded row"},
    {{Lagrange.ModelAccess.MediaJob, :by_ref, :another_tenant},
     "selects by a provider and job_ref argument no generated input matches to the seeded row"},
    {{Lagrange.ModelAccess.MediaJob, :overdue, :another_tenant},
     "selects rows whose poll time has passed, which a freshly seeded row has not"},
    # An action the kit cannot build fails the run unless named here (kit-verify-1201 F7).
    {{Lagrange.ModelAccess.MediaJob, :poll_overdue},
     "a generic action of the :poll schedule with no tenant, policy or transition to derive; " <>
       "media_webhook_test.exs runs it over overdue jobs"}
  ]
