# The test kit gives the loop its database, as every package gets one: a run database cloned
# from a template of these migrations on the kit's server. The pool holds the run's
# max_cases plus the reserve (`testing/FR-060`).
repo = Application.fetch_env!(:lagrange_loop, Lagrange.Loop.Repo)

# A test takes the heavy-run seats it sets up, never the host's: a host bound in the
# environment a prepush runs in would make a test's run wait on the host seats that
# prepush and its neighbours hold (`testing/FR-1231`).
System.delete_env("GATEHOUSE_HOST_HEAVY_RUNS")
System.delete_env("GATEHOUSE_HOST_HEAVY_PORT")

# A test reads no host profile of the machine it runs on: the default path holds no file.
System.put_env(
  "LAGRANGE_LOOP_HOST",
  Path.join(System.tmp_dir!(), "lagrange-loop-test-#{System.os_time()}/no_loop_host.exs")
)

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
