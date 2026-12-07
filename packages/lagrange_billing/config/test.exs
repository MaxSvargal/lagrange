import Config

# The data options of the suite's start (`testing/FR-1636`): `LagrangeTestKit.start_platform/1` reads
# them, and mounts the derived suites of `Lagrange.Billing` unless `derived: false` says no.
config :lagrange_test_kit, LagrangeTestKit,
  migrations:
    Enum.map(
      ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_kernel/dev/standalone
         lagrange_kernel/test/support),
      &Path.expand("../../#{&1}/migrations", __DIR__)
    )

# An uncovered declaration fact fails `mix lagrange_test_kit.inventory` (`testing/FR-1268`).
config :lagrange_test_kit, inventory: :gate

# Actions the access matrix cannot call with a generated input: `start` and `open` settle a charge
# whose `payment_ref` a provider names, the same reason the hand derived suite skips `start`; `grant`
# is keyed on a confirmed payment and returns the skipped upsert of a payment no charge holds; the
# `CreditPack` `seed` takes a key of a fixed shape that a generated input does not meet, so its
# refusal is the key's, not the policy's.
config :lagrange_test_kit, LagrangeTestKit,
  matrix_skip: [
    {Lagrange.Billing.Subscription, :start},
    {Lagrange.Billing.SubscriptionCharge, :open},
    {Lagrange.Billing.CreditGrant, :grant},
    {Lagrange.Billing.CreditPack, :seed}
  ]

# The product the mounted suites of `Lagrange.Billing` run under: an ordinary member, so the matrix
# pins that a member's write is refused and a platform admin's is allowed.
config :lagrange_test_kit, product: Lagrange.Billing.MatrixProduct
