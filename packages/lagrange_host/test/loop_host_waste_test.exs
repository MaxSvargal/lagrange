defmodule LagrangeHost.LoopHostWasteTest do
  # protects: deployment/FR-1671 the loop_host role installs the nightly
  # agent-waste pass: a root grant that lets the steward read each loop account's
  # session transcripts and nothing more, naming an account it cannot grant, and
  # the pass's service and daily timer.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @access Path.join(@role, "files/lagrange-waste-access")

  @setfacl ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_LOG"
  case "$*" in *bad/.claude*) echo "setfacl: Operation not supported" >&2; exit 1 ;; esac
  """

  defp grant(dir, accounts) do
    stub = Path.join(dir, "setfacl")
    File.write!(stub, @setfacl)
    File.chmod!(stub, 0o755)
    homes = Path.join(dir, "homes")

    for a <- ["dev1", "bad"], do: File.mkdir_p!(Path.join([homes, a, ".claude", "projects"]))
    File.mkdir_p!(Path.join([homes, "dev2", ".claude"]))

    {out, status} =
      System.cmd(@access, ["steward", homes | accounts],
        env: [{"LAGRANGE_SETFACL", stub}, {"STUB_LOG", Path.join(dir, "log")}],
        stderr_to_stdout: true
      )

    {status, out, homes}
  end

  @tag scenario: "deployment/FR-1671/S1"
  test "the steward gets read of each account's projects and execute above, never write",
       %{tmp_dir: dir} do
    {0, out, homes} = grant(dir, ["dev1"])

    assert out =~ "granted dev1"
    log = File.read!(Path.join(dir, "log")) |> String.split("\n", trim: true)

    assert log == [
             "-m u:steward:--x #{homes}/dev1 #{homes}/dev1/.claude",
             "-R -m u:steward:r-X #{homes}/dev1/.claude/projects",
             "-R -d -m u:steward:r-X #{homes}/dev1/.claude/projects"
           ]

    refute Enum.any?(log, &(&1 =~ "u:steward:rw"))
  end

  @tag scenario: "deployment/FR-1671/S1"
  test "an account that cannot be granted is named and the others still are", %{tmp_dir: dir} do
    {0, out, _homes} = grant(dir, ["bad", "dev2", "dev1"])

    assert out =~ "unread bad: setfacl: Operation not supported"
    assert out =~ ~r/unread dev2: no .*dev2\/\.claude\/projects/
    assert out =~ "granted dev1"
  end

  @tag scenario: "deployment/FR-1671/S1"
  test "the script refuses a call with no account", %{tmp_dir: dir} do
    {out, status} = System.cmd(@access, ["steward", dir], stderr_to_stdout: true)
    assert status == 2
    assert out =~ "usage: lagrange-waste-access"
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-1671/S2"
  test "the role installs the grant, the service and the daily timer", %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    script = Path.join(dir, "bin/lagrange-waste-access")
    File.mkdir_p!(Path.dirname(script))
    drafts = Path.join(dir, "drafts")

    play(
      dir,
      %{
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_account" => user(),
        "lagrange_steward_unit_dir" => units,
        "lagrange_steward_etc" => Path.join(dir, "etc"),
        "lagrange_steward_checkout" => Path.join(dir, "steward/lagrange"),
        "lagrange_waste_access_script" => script,
        "lagrange_waste_drafts_dir" => drafts,
        "lagrange_waste_accounts" => ["dev1", "dev2"]
      },
      ["waste.yml"],
      []
    )

    assert File.stat!(script).mode |> Bitwise.band(0o111) != 0
    assert File.dir?(drafts)
    assert File.stat!(drafts).uid == File.stat!(dir).uid
    service = File.read!(Path.join(units, "lagrange-waste.service"))
    assert service =~ "ExecStartPre=+#{script} lagrange-steward /home dev1 dev2\n"

    assert service =~
             "exec mix lagrange.loop metrics --waste --scan /home --accounts dev1,dev2 --drafts #{drafts}"

    assert service =~ "User=#{user()}\n"
    timer = File.read!(Path.join(units, "lagrange-waste.timer"))
    assert timer =~ "OnCalendar=*-*-* 05:10:00\n"
    assert timer =~ "Persistent=true\n"
  end

  defp group do
    {name, 0} = System.cmd("id", ["-gn"])
    String.trim(name)
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-1931/S1"
  test "the service writes its output to a file of the loop group under umask 0027", %{
    tmp_dir: dir
  } do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    logs = Path.join(dir, "logs")
    script = Path.join(dir, "bin/lagrange-waste-access")
    File.mkdir_p!(Path.dirname(script))

    play(
      dir,
      %{
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_account" => user(),
        "lagrange_steward_unit_dir" => units,
        "lagrange_steward_etc" => Path.join(dir, "etc"),
        "lagrange_steward_checkout" => Path.join(dir, "steward/lagrange"),
        "lagrange_waste_access_script" => script,
        "lagrange_waste_drafts_dir" => Path.join(dir, "drafts"),
        "lagrange_waste_log_dir" => logs,
        "lagrange_waste_log_group" => group(),
        "lagrange_waste_accounts" => ["dev1"]
      },
      ["waste.yml"],
      []
    )

    service = File.read!(Path.join(units, "lagrange-waste.service"))
    assert service =~ "StandardOutput=append:#{logs}/waste.log\n"
    assert service =~ "StandardError=append:#{logs}/waste.log\n"
    assert service =~ "Group=loopers\n"
    assert service =~ "UMask=0027\n"
    assert File.stat!(logs).mode |> Bitwise.band(0o7777) == 0o2770
  end
end
