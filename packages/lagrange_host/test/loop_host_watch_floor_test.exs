# protects: deployment/FR-9176/S1 the loop_host role holds the watches' memory floor on app.slice, the owner's user
# manager and the slices above it, a second converge changing nothing; deployment/FR-9391/S1 systemd-oomd judges
# lagrange-runs.slice and never the whole user manager, with or without a watch; deployment/FR-9176/S2 a floor that does not fit under app.slice's MemoryHigh fails the play and
# writes no slice; deployment/FR-9176/S3 a watched row's loop unit gets ManagedOOMPreference=avoid and its floor, an
# unwatched one neither
defmodule LagrangeHost.LoopHostWatchFloorTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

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

  @watched [
    %{"name" => "lagrange", "watch" => true},
    %{"name" => "resher", "watch" => true},
    %{"name" => "docs"}
  ]

  defp slices(dir, extra \\ %{}) do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])

    play(
      dir,
      Map.merge(
        %{
          "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
          "lagrange_acct" => %{"name" => user()},
          "lagrange_acct_home" => Path.join(dir, "home"),
          "lagrange_acct_uid" => String.trim(uid),
          "lagrange_acct_gid" => String.trim(gid),
          "lagrange_loop_repos" => @watched
        },
        extra
      ),
      ~w(slices.yml),
      [{"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp manager_oomd(dir, uid),
    do: File.read!(Path.join([dir, "systemd", "user@#{uid}.service.d", "20-lagrange-oomd.conf"]))

  defp user_unit(dir, name), do: Path.join([dir, "home/.config/systemd/user", name])

  @tag scenario: ["deployment/FR-9176/S1", "deployment/FR-9391/S1"]
  test "S1 the floor of two watches holds up to user.slice and oomd judges the run slice",
       %{tmp_dir: dir} do
    {out, 0} = slices(dir)
    {uid, 0} = System.cmd("id", ["-u"])
    uid = String.trim(uid)

    app = File.read!(user_unit(dir, "app.slice.d/10-lagrange.conf"))
    assert app =~ ~r/^MemoryMin=4%$/m, app

    for unit <- ["user.slice", "user-#{uid}.slice", "user@#{uid}.service"] do
      body = File.read!(Path.join([dir, "systemd", unit <> ".d", "20-lagrange-watch-floor.conf"]))
      assert body =~ ~r/^MemoryMin=4%$/m, "#{unit}: #{body}"
    end

    runs = File.read!(user_unit(dir, "lagrange-runs.slice"))
    assert runs =~ ~r/^ManagedOOMMemoryPressure=kill$/m, runs
    assert runs =~ ~r/^ManagedOOMMemoryPressureLimit=60%$/m, runs
    refute runs =~ "ManagedOOMPreference", runs
    assert manager_oomd(dir, uid) =~ ~r/^\[Service\]\nManagedOOMMemoryPressure=auto$/m
    assert runs =~ ~r/^MemoryMax=\d+%$/m, runs
    assert File.read!(Path.join(dir, "log")) =~ "systemctl --system daemon-reload", out

    {again, 0} = slices(dir)
    assert again =~ "changed=0", again
  end

  test "a host that proves main holds check.slice's floor on top of the watches'", %{tmp_dir: dir} do
    repos = [%{"name" => "lagrange", "watch" => true, "prepush" => true}]
    {_, 0} = slices(dir, %{"lagrange_loop_repos" => repos})

    check = File.read!(user_unit(dir, "check.slice"))
    assert check =~ ~r/^MemoryMin=20%$/m, check
    assert check =~ ~r/^CPUWeight=1000$/m, check

    floor = File.read!(Path.join(dir, "systemd/user.slice.d/20-lagrange-watch-floor.conf"))
    assert floor =~ ~r/^MemoryMin=22%$/m, floor
  end

  @tag scenario: "deployment/FR-9391/S1"
  test "S1 without a watch the user manager is still not judged as one", %{tmp_dir: dir} do
    {out, 0} = slices(dir, %{"lagrange_loop_repos" => [%{"name" => "docs"}]})
    {uid, 0} = System.cmd("id", ["-u"])

    assert manager_oomd(dir, String.trim(uid)) =~ ~r/^ManagedOOMMemoryPressure=auto$/m
    assert File.read!(Path.join(dir, "log")) =~ "systemctl --system daemon-reload", out
  end

  @tag scenario: "deployment/FR-9176/S2"
  test "S2 a floor over app.slice's MemoryHigh is refused, no slice written", %{tmp_dir: dir} do
    {out, code} = slices(dir, %{"lagrange_loop_watch_memory_min_pct" => 30})

    assert code != 0, out
    assert out =~ "the watches' memory floor, 60% of physical memory", out
    assert out =~ "does not fit under app.slice's MemoryHigh 50%", out
    refute File.exists?(user_unit(dir, "app.slice.d/10-lagrange.conf"))
    refute File.exists?(Path.join(dir, "systemd/user.slice.d/20-lagrange-watch-floor.conf"))
  end

  @tag scenario: "deployment/FR-9176/S3"
  test "S3 a watched loop unit is avoided by oomd above its floor, an unwatched one is not",
       %{tmp_dir: dir} do
    mirror = seed_mirror(dir)
    mirror_copy(dir, "fresh")
    publish_marketplace(dir, mirror)

    for name <- ~w(demo fresh) do
      path = Path.join(home(dir, "dev1"), ".config/systemd/user/lagrange-loop-#{name}.service")
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "[Service]\n")
    end

    opts = [
      repos: [
        %{"name" => "demo", "branch" => "develop", "watch" => true},
        %{"name" => "fresh", "branch" => "develop"}
      ]
    ]

    {out, 0} = converge(dir, %{"name" => "dev1"}, opts)

    units = Path.join(home(dir, "dev1"), ".config/systemd/user")
    body = File.read!(Path.join(units, "lagrange-loop-demo.service.d/10-lagrange-oom.conf"))
    assert body =~ ~r/^\[Service\]$/m, body
    assert body =~ ~r/^ManagedOOMPreference=avoid$/m, body
    assert body =~ ~r/^MemoryMin=2%$/m, body
    fresh = Path.join(units, "lagrange-loop-fresh.service.d/10-lagrange-oom.conf")
    refute File.exists?(fresh), out
  end
end
