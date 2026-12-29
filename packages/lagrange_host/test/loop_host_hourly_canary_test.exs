defmodule LagrangeHost.LoopHostHourlyCanaryTest do
  # protects: deployment/FR-1673 the hourly canary helper seeds an empty
  # mirror once with the fixed canary change, reopens its one task with a
  # `canary: start` commit, leaves an open round alone, and the health pass's
  # service names the canary's checkout and mirror.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @helper Path.join(@role, "files/lagrange-hourly-canary")
  @tasks "openspec/changes/touch-the-canary-file/tasks.md"

  defp helper(args) do
    {out, status} = System.cmd(@helper, args, stderr_to_stdout: true)
    {status, String.trim(out)}
  end

  defp git!(args) do
    {out, 0} = System.cmd("git", args, stderr_to_stdout: true)
    String.trim(out)
  end

  defp subjects(mirror), do: git!(["--git-dir", mirror, "log", "--format=%s", "main"])

  defp mirror!(dir) do
    mirror = Path.join(dir, "canary.git")
    git!(["init", "-q", "--bare", "-b", "main", mirror])
    mirror
  end

  @tag scenario: "deployment/FR-1673/S1"
  test "an empty mirror is seeded once with the closed canary task", %{tmp_dir: dir} do
    mirror = mirror!(dir)
    assert helper(["seed", mirror, "main"]) == {0, "seeded"}
    assert helper(["seed", mirror, "main"]) == {0, "seeded already"}
    assert subjects(mirror) == "canary: seed the fixed canary change"
    assert git!(["--git-dir", mirror, "show", "main:" <> @tasks]) =~ "- [x] 1.1 "
  end

  @tag scenario: "deployment/FR-1673/S2"
  test "start reopens the task once and leaves an open round alone", %{tmp_dir: dir} do
    mirror = mirror!(dir)
    {0, _} = helper(["seed", mirror, "main"])

    assert {0, "started " <> _} = helper(["start", mirror, "main"])
    assert git!(["--git-dir", mirror, "show", "main:" <> @tasks]) =~ "- [ ] 1.1 "
    assert subjects(mirror) =~ ~r/\Acanary: start \d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\n/

    assert {0, "open: " <> _} = helper(["start", mirror, "main"])
    assert length(String.split(subjects(mirror), "\n")) == 2
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-1673/S3"
  test "the health pass's service names the canary's checkout and mirror", %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    script = Path.join(dir, "bin/lagrange-health-units")
    File.mkdir_p!(Path.dirname(script))

    play(
      dir,
      %{
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_unit_dir" => units,
        "lagrange_steward_etc" => Path.join(dir, "etc"),
        "lagrange_steward_checkout" => Path.join(dir, "steward/lagrange"),
        "lagrange_health_units_script" => script,
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_health_trainq_script" => Path.join(dir, "bin/lagrange-health-trainq"),
        "lagrange_health_accounts" => ["dev1"],
        "lagrange_hourly_canary_repo" => "canary",
        "lagrange_hourly_canary_checkout" => "/home/dev1/loops/canary"
      },
      ["health.yml"],
      []
    )

    service = File.read!(Path.join(units, "lagrange-health.service"))
    assert service =~ " --slo --canary /home/dev1/loops/canary:/srv/git/canary.git'\n"
  end
end
