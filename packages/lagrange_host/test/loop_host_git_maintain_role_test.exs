# protects: the loop_host role writes the repack's service in lagrange-runs.slice, its hourly timer and enables it
defmodule LagrangeHost.LoopHostGitMaintainRoleTest do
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

  test "the account gets the repack's units and its enabled timer", %{tmp_dir: dir} do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])

    {out, 0} =
      play(
        dir,
        %{
          "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
          "lagrange_loop_git_maintain" => "/usr/local/bin/lagrange-git-maintain",
          "lagrange_acct" => %{"name" => user()},
          "lagrange_acct_home" => Path.join(dir, "home"),
          "lagrange_acct_uid" => String.trim(uid),
          "lagrange_acct_gid" => String.trim(gid)
        },
        ~w(git_maintain.yml),
        [{"STUB_LOG", Path.join(dir, "log")}]
      )

    units = Path.join(dir, "home/.config/systemd/user")
    service = File.read!(Path.join(units, "lagrange-git-maintain.service"))
    assert service =~ ~r/^Slice=lagrange-runs.slice$/m, service
    assert service =~ ~r|^ExecStart=/usr/local/bin/lagrange-git-maintain$|m, service

    assert File.read!(Path.join(units, "lagrange-git-maintain.timer")) =~
             ~r/^OnCalendar=\*-\*-\* \*:20:00$/m

    assert {:ok, "../lagrange-git-maintain.timer"} =
             File.read_link(Path.join(units, "timers.target.wants/lagrange-git-maintain.timer"))

    assert File.read!(Path.join(dir, "log")) =~
             "systemctl --user enable --now lagrange-git-maintain.timer",
           out
  end
end
