Code.require_file("support/tree_fixture.exs", __DIR__)
Gatehouse.Tests.Recorder.attach()
Code.require_file("support/history_fixture.exs", __DIR__)
Code.require_file("support/skill_checks.exs", __DIR__)

# A test's fixture repository names its own base, never the run's: a
# `GATEHOUSE_BASE=server/main` prepush would point every diff check in a
# fixture at a ref it lacks (`verification/FR-1003`).
Gatehouse.Config.put_override(:base_env, :unset)

# A test reads the host readings and the waiting room it sets, never the machine's (`testing/FR-9330`).
System.put_env("GATEHOUSE_PROC", Path.join(System.tmp_dir!(), "gatehouse-test-no-proc"))

System.put_env(
  "GATEHOUSE_ROOM",
  Path.join(System.tmp_dir!(), "gatehouse-test-room-#{System.pid()}")
)

# A test's worktrees share the deps caches of its own run, never the account's (`testing/FR-1109`).
System.put_env(
  "GATEHOUSE_DEPS_CACHE",
  Path.join(System.tmp_dir!(), "gatehouse-test-deps-#{System.pid()}")
)

ExUnit.start(timeout: 180_000)
