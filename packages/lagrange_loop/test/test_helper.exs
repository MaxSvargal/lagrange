# The test kit gives the loop its database, as every package gets one: a run database cloned
# from a template of these migrations on the kit's server. The pool holds the run's
# max_cases plus the reserve (`testing/FR-060`).
repo = Application.fetch_env!(:lagrange_loop, Lagrange.Loop.Repo)

Application.put_env(
  :lagrange_loop,
  Lagrange.Loop.Repo,
  Keyword.put(repo, :pool_size, Lagrange.TestKit.PoolSize.size())
)

LagrangeTestKit.start(
  repos: [Lagrange.Loop.Repo],
  migrations: [Path.expand("../priv/repo/migrations", __DIR__)],
  sandbox: :manual
)
