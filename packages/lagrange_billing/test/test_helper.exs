migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_kernel/dev/standalone
       lagrange_kernel/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

LagrangeTestKit.start_platform(
  product: Lagrange.Platform.Test.FixtureProduct,
  migrations: migrations
)
