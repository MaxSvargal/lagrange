# The test kit gives the loop its database, as every package gets one: a run database cloned
# from a template of these migrations on the kit's server. The pool holds the run's
# max_cases plus the reserve (`testing/FR-060`).
repo = Application.fetch_env!(:lagrange_loop, Lagrange.Loop.Repo)

# A test takes the heavy-run seats it sets up, never the host's: a host bound in the
# environment a prepush runs in would make a test's run wait on the host seats that
# prepush and its neighbours hold (`testing/FR-1231`).
System.delete_env("GATEHOUSE_HOST_HEAVY_RUNS")
System.delete_env("GATEHOUSE_HOST_HEAVY_PORT")

# A slot of a test shares the deps caches of its own run, never the account's (`testing/FR-1109`).
System.put_env(
  "GATEHOUSE_DEPS_CACHE",
  Path.join(System.tmp_dir!(), "gatehouse-test-deps-#{System.pid()}")
)

Application.put_env(
  :lagrange_loop,
  Lagrange.Loop.Repo,
  Keyword.put(repo, :pool_size, Lagrange.TestKit.PoolSize.size())
)

LagrangeTestKit.start()

# Git writes no trace while this directory is missing; a test that counts git processes
# makes it for the count.
System.put_env(
  "GIT_TRACE2_EVENT",
  Path.join(System.tmp_dir!(), "lagrange-loop-git-#{System.pid()}/trace")
)

watch_dir = Path.expand(".") <> ".loop"
unless File.exists?(watch_dir), do: ExUnit.after_suite(fn _ -> File.rm_rf(watch_dir) end)
