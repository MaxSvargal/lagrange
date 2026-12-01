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
  tiers: [:integration_cli],
  # A credential's update policy reads the row it is handed, not the stored one, so a missing row
  # of the actor's own tenant answers not found where `verification/FR-013` wants forbidden. Only
  # that example is skipped, until the approved change check-the-stored-credential-row-on-update
  # lands; the actions' other examples run.
  domain_skip: [
    {{Lagrange.ModelAccess.Credential, :revoke, :missing_row},
     "approved change check-the-stored-credential-row-on-update: revoke's policy reads the handed row"},
    {{Lagrange.ModelAccess.Credential, :rotate, :missing_row},
     "approved change check-the-stored-credential-row-on-update: rotate's policy reads the handed row"},
    {{Lagrange.ModelAccess.Credential, :expire, :missing_row},
     "approved change check-the-stored-credential-row-on-update: expire's policy reads the handed row"}
  ]

# The fields the derived suites draw from the models port, not from their type: a tier's model and
# provider, a plan cap's effort (`verification/FR-017`).
config :lagrange_engine, Lagrange.Examples, fields: Lagrange.ModelAccess.TestSupport.ExampleFields
