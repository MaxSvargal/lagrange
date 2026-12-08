# protects: coding-loop/FR-2242, the units collector writes one `seat BYTES GARBAGE_BYTES PATH` line per lane-gate seat
# clone of each account, from du and git count-objects, for the health pass to hold to its bounds
defmodule LagrangeHost.LoopHostHealthSeatDiskTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-health-units")

  @stubs %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:1000:1000:$2:$STUB_HOMES/$2:/bin/sh"
|,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "journalctl" => "#!/bin/sh\nexit 0\n",
    "id" => "#!/bin/sh\necho 1000\n"
  }

  @git_env [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]

  @tag scenario: "coding-loop/FR-2242/S3"
  test "the collector writes a seat line with the clone's bytes and garbage", %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @stubs do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    clone = Path.join(dir, "homes/gate/lane-gate/demo")
    {_, 0} = System.cmd("git", ["init", "-q", "--initial-branch=main", clone], env: @git_env)
    File.write!(Path.join(clone, ".git/objects/pack/tmp_pack_x"), String.duplicate("g", 3000))
    File.mkdir_p!(Path.join(dir, "homes/gate/lane-gate/not-a-clone"))
    units = Path.join(dir, "units")

    {out, 0} =
      System.cmd(@script, [units, "gate"],
        env:
          @git_env ++
            [
              {"PATH", bin <> ":" <> System.get_env("PATH")},
              {"STUB_HOMES", Path.join(dir, "homes")},
              {"LAGRANGE_ID", Path.join(bin, "id")},
              {"LAGRANGE_MIX_CONF", Path.join(dir, "no-mix.env")}
            ],
        stderr_to_stdout: true
      )

    assert [line] =
             units
             |> Path.join("seatdisk-gate.txt")
             |> File.read!()
             |> String.split("\n", trim: true),
           out

    assert ["seat", bytes, garbage, ^clone] = String.split(line, " ")
    assert String.to_integer(garbage) >= 2048
    assert String.to_integer(bytes) >= 3000
  end
end
