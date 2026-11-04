migrations =
  Enum.map(
    ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
       lagrange_kernel/dev/standalone
       lagrange_kernel/test/support),
    &Path.expand("../../#{&1}/migrations", __DIR__)
  )

LagrangeTestKit.start_platform(
  product: Lagrange.Platform.Test.FixtureProduct,
  objects: {:lagrange_storage, Lagrange.Storage.Objects},
  migrations: migrations
)
