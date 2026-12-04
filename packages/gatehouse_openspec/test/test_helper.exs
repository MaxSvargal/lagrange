Code.require_file("support/tree_fixture.exs", __DIR__)
Gatehouse.Tests.Recorder.attach()
Code.require_file("support/history_fixture.exs", __DIR__)
Code.require_file("support/skill_checks.exs", __DIR__)

# A test's fixture repository names its own base, never the run's: a
# `GATEHOUSE_BASE=server/main` prepush would point every diff check in a
# fixture at a ref it lacks (`verification/FR-1003`).
Gatehouse.Config.put_override(:base_env, :unset)

ExUnit.start(timeout: 180_000)
