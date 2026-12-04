# protects: deployment/FR-1589/S4 the loop_host role writes lagrange-filler.slice, its settings and its enabled timer
# only on a check host, and a loop host has neither
defmodule LagrangeHost.LoopHostFillerRoleTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @bins %{
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do shift; done
shift
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
|
  }

  defp converge(dir, kind) do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])

    play(
      dir,
      %{
        "lagrange_loop_host_kind" => kind,
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "main", "prepush" => true}],
        "lagrange_acct" => %{"name" => user()},
        "lagrange_acct_home" => Path.join(dir, "home"),
        "lagrange_acct_uid" => String.trim(uid),
        "lagrange_acct_gid" => String.trim(gid)
      },
      ~w(filler.yml),
      [{"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp user_units(dir), do: Path.join(dir, "home/.config/systemd/user")

  @tag scenario: "deployment/FR-1589/S4"
  test "S4 a check host gets the filler slice and its enabled timer, a loop host neither", %{
    tmp_dir: dir
  } do
    check = Path.join(dir, "check")
    File.mkdir_p!(check)
    {out, 0} = converge(check, "check")

    slice = File.read!(Path.join(user_units(check), "lagrange-filler.slice"))
    assert slice =~ ~r/^\[Slice\]$/m, slice
    assert slice =~ ~r/^CPUWeight=10$/m, slice
    assert slice =~ ~r/^IOWeight=10$/m, slice
    assert slice =~ ~r/^MemoryHigh=25%$/m, slice
    assert slice =~ ~r/^MemoryMax=30%$/m, slice

    timer = File.read!(Path.join(user_units(check), "lagrange-filler.timer"))
    assert timer =~ ~r|^OnCalendar=\*:0/5$|m, timer

    assert File.read!(Path.join(user_units(check), "lagrange-filler.service")) =~
             ~r/^ExecStart=.*lagrange-filler$/m

    assert {:ok, "../lagrange-filler.timer"} =
             File.read_link(
               Path.join(user_units(check), "timers.target.wants/lagrange-filler.timer")
             )

    env = File.read!(Path.join(check, "home/.config/lagrange/filler.env"))
    assert env =~ ~r/^FILLER_CALM_S=300$/m, env
    assert env =~ ~r/^FILLER_PROVE=demo$/m, env
    assert env =~ "FILLER_WARM=demo:main:#{Path.join(check, "home/lane-gate/demo")}", env

    assert File.read!(Path.join(check, "log")) =~
             "systemctl --user enable --now lagrange-filler.timer",
           out

    {again, 0} = converge(check, "check")
    assert again =~ "changed=0", again

    loop = Path.join(dir, "loop")
    File.mkdir_p!(loop)
    {out, 0} = converge(loop, "loop")

    for name <-
          ~w(lagrange-filler.slice lagrange-filler.timer lagrange-filler.service timers.target.wants/lagrange-filler.timer) do
      refute File.exists?(Path.join(user_units(loop), name)), out
    end

    refute File.exists?(Path.join(loop, "home/.config/lagrange/filler.env")), out
    refute File.read!(Path.join(loop, "log")) =~ "lagrange-filler", out
  end
end
