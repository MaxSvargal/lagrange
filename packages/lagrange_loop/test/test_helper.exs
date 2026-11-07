# The test kit gives the loop its database, as every package gets one: a run database cloned
# from a template of these migrations on the kit's server.
LagrangeTestKit.start(
  repos: [Lagrange.Loop.Repo],
  migrations: [Path.expand("../priv/repo/migrations", __DIR__)],
  sandbox: :manual
)
