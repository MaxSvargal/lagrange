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

  defp converge(dir) do
    bin = write_bins(dir, @bins)
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])

    play(
      dir,
      %{
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_acct" => %{"name" => user()},
        "lagrange_acct_home" => Path.join(dir, "home"),
        "lagrange_acct_uid" => String.trim(uid),
        "lagrange_acct_gid" => String.trim(gid),
        "lagrange_loop_slice_units" => Path.join(dir, "system")
      },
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
end
