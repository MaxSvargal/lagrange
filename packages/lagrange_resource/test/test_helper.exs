alias Lagrange.Resource.TestRepo

LagrangeTestKit.start(
  repos: [TestRepo],
  migrations: [Path.expand("../priv/test_migrations", __DIR__)],
  sandbox: :manual
)
