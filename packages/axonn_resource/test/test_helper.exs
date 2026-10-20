alias Axonn.Resource.TestRepo

AxonnTestKit.start(
  repos: [TestRepo],
  migrations: [Path.expand("../priv/test_migrations", __DIR__)],
  sandbox: :manual
)
