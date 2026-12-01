import Config

# The data options of the suite's start (`testing/FR-1636`): `LagrangeTestKit.start_platform/1` reads
# them, and mounts the derived suites of every domain of `ash_domains` unless `derived: false` says no.
config :lagrange_test_kit, LagrangeTestKit,
  migrations:
    Enum.map(
      ~w(lagrange_kernel/priv/repo lagrange_model_access/priv/repo lagrange_engine/priv/repo
         lagrange_observability/priv/repo lagrange_kernel/dev/standalone
         lagrange_kernel/test/support),
      &Path.expand("../../#{&1}/migrations", __DIR__)
    )

# Domains whose derived examples fail on correct behaviour today: the kit's generators and matrix
# cannot build their inputs (an encrypted secret, a sign-in strategy, a token argument, an action
# only the runtime calls). Each is dropped with the reason below and returns when the draft
# `make-the-derived-suites-pass-the-domains-the-platform-drops` lands (`testing/FR-1636`).
config :lagrange_test_kit, LagrangeTestKit,
  domains: [
    except: [
      Lagrange.Accounts,
      Lagrange.Operators,
      Lagrange.Webhooks,
      Lagrange.Integrations,
      Lagrange.Metering,
      Lagrange.Outbox
    ]
  ],
  reason:
    "the kit's generators and access matrix cannot build these domains' inputs (secrets, sign-in strategies, token arguments); see the draft make-the-derived-suites-pass-the-domains-the-platform-drops"

# Actions the access matrix cannot call with a seeded row: `discard_stranded` removes only a
# `provisioning` row whose provisioning never finished, and its `IsStranded` guard refuses the
# fresh row a cell seeds (`{:invalid, :inserted_at}` as a platform admin, `{:invalid, :created_by_id}`
# as a member), so a cell's verdict would be the guard's, not the policy's. Found by kit-1201b, when
# an allowed cell stopped passing on an error.
config :lagrange_test_kit, LagrangeTestKit,
  matrix_skip: [
    {Lagrange.Tenancy.Tenant, :discard_stranded}
  ]
