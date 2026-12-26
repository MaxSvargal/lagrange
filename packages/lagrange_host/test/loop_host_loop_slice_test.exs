# protects: deployment/FR-2630/S1 the loop_host role writes loop.slice above every other slice of the owner's user
# manager and a drop-in that weighs the owner's system user slice above a pool lane account's, and a second converge
# changes nothing
defmodule LagrangeHost.LoopHostLoopSliceTest do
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

  defp converge(dir, vars \\ %{}) do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])

    play(
      dir,
      Map.merge(vars, %{
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_acct" => %{"name" => user()},
        "lagrange_acct_home" => Path.join(dir, "home"),
        "lagrange_acct_uid" => String.trim(uid),
        "lagrange_acct_gid" => String.trim(gid),
        "lagrange_loop_slice_units" => Path.join(dir, "system")
      }),
      ~w(slices.yml),
      [{"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp weight(file) do
    [_, n] = Regex.run(~r/^CPUWeight=(\d+)$/m, File.read!(file))
    String.to_integer(n)
  end

  @tag scenario: "deployment/FR-2630/S1"
  test "S1 the loops outweigh every slice of the manager and the owner outweighs a pool lane",
       %{tmp_dir: dir} do
    {out, 0} = converge(dir)
    assert out =~ ~r/changed=[1-9]/, out

    user = Path.join(dir, "home/.config/systemd/user")
    loop = weight(Path.join(user, "loop.slice"))

    {:ok, defaults} =
      YamlElixir.read_from_file(
        Path.join(LagrangeHost.package_roles(), "loop_host/defaults/main.yml")
      )

    others =
      [{"lagrange.slice", 100}, {"user.slice", defaults["lagrange_loop_container_cpu_weight"]}] ++
        for file <- ~w(prepush.slice heavy.slice app.slice.d/10-lagrange.conf),
            do: {file, weight(Path.join(user, file))}

    for {file, w} <- others, do: assert(loop > w, "loop.slice #{loop} is not above #{file} #{w}")

    {uid, 0} = System.cmd("id", ["-u"])
    owner = Path.join(dir, "system/user-#{String.trim(uid)}.slice.d/10-lagrange-loop.conf")
    assert weight(owner) > 100, File.read!(owner)
    assert File.read!(Path.join(dir, "log")) =~ ~r/^systemctl daemon-reload$/m

    {again, 0} = converge(dir)
    assert again =~ "changed=0", again
  end

  defp memory(dir, file) do
    text = File.read!(Path.join([dir, "home/.config/systemd/user", file]))
    for [_, k, v] <- Regex.scan(~r/^Memory(High|Max)=(.+)$/m, text), into: %{}, do: {k, v}
  end

  @tag scenario: "deployment/FR-2630/S1"
  test "a host raises the memory of the loops alone; unset, they take the ceilings of app.slice",
       %{tmp_dir: dir} do
    work = %{"lagrange_loop_work_memory_high" => "15%", "lagrange_loop_work_memory_max" => "20%"}
    app = "app.slice.d/10-lagrange.conf"

    {_, 0} = converge(dir, work)
    assert memory(dir, "loop.slice") == %{"High" => "15%", "Max" => "20%"}

    own = %{"lagrange_loop_slice_memory_high" => "16G", "lagrange_loop_slice_memory_max" => "19G"}
    {_, 0} = converge(dir, Map.merge(work, own))
    assert memory(dir, "loop.slice") == %{"High" => "16G", "Max" => "19G"}
    assert memory(dir, app) == %{"High" => "15%", "Max" => "20%"}
  end
end
