# protects: coding-loop/FR-2242, the units collector writes one `seat BYTES GARBAGE_BYTES PATH` line per lane-gate seat
# clone of each account, from du and git count-objects, for the health pass to hold to its bounds; coding-loop/FR-2633,
# it measures a seat at most once per LAGRANGE_SEATDISK_SECONDS and reprints the kept line in between;
# deployment/FR-2637, only the --disk mode walks the seats, never the pass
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
    "id" => "#!/bin/sh\necho 1000\n",
    "du" => ~S|#!/bin/sh
echo "du $*" >> "$STUB_DU"
for c in /usr/bin/du /bin/du; do [ -x "$c" ] && exec "$c" "$@"; done
exit 127
|
  }

  @git_env [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @stubs do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    clone = Path.join(dir, "homes/gate/lane-gate/demo")
    {_, 0} = System.cmd("git", ["init", "-q", "--initial-branch=main", clone], env: @git_env)
    %{bin: bin, clone: clone}
  end

  defp collect(dir, bin, extra \\ []) do
    units = Path.join(dir, "units")

    {out, 0} = run(dir, bin, extra, ["--disk", units, "gate"])

    units
    |> Path.join("seatdisk-gate.txt")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> then(&{&1, out})
  end

  defp run(dir, bin, extra, args) do
    System.cmd(@script, args,
      env:
        @git_env ++
          [
            {"PATH", bin <> ":" <> System.get_env("PATH")},
            {"STUB_HOMES", Path.join(dir, "homes")},
            {"STUB_DU", Path.join(dir, "du.log")},
            {"LAGRANGE_ID", Path.join(bin, "id")},
            {"LAGRANGE_MIX_CONF", Path.join(dir, "no-mix.env")}
          ] ++ extra,
      stderr_to_stdout: true
    )
  end

  defp du_calls(dir) do
    case File.read(Path.join(dir, "du.log")) do
      {:ok, log} -> log |> String.split("\n", trim: true) |> length()
      _ -> 0
    end
  end

  defp grow(clone), do: File.write!(Path.join(clone, "big"), String.duplicate("b", 50_000))

  @tag scenario: "coding-loop/FR-2242/S3"
  test "the collector writes a seat line with the clone's bytes and garbage", %{
    tmp_dir: dir,
    bin: bin,
    clone: clone
  } do
    File.write!(Path.join(clone, ".git/objects/pack/tmp_pack_x"), String.duplicate("g", 3000))
    File.mkdir_p!(Path.join(dir, "homes/gate/lane-gate/not-a-clone"))

    {lines, out} = collect(dir, bin)
    assert [line] = lines, out

    assert ["seat", bytes, garbage, ^clone] = String.split(line, " ")
    assert String.to_integer(garbage) >= 2048
    assert String.to_integer(bytes) >= 3000
  end

  @tag scenario: "coding-loop/FR-2633/S1"
  test "a second run within the hour reprints the kept seat line", %{
    tmp_dir: dir,
    bin: bin,
    clone: clone
  } do
    {[first], out} = collect(dir, bin)
    grow(clone)
    {lines, out2} = collect(dir, bin)

    assert lines == [first], out <> out2
    assert du_calls(dir) == 1
    assert ["seat", _, _, ^clone] = String.split(first, " ")
  end

  @tag scenario: "coding-loop/FR-2633/S2"
  test "a kept line past the bound is measured again", %{tmp_dir: dir, bin: bin, clone: clone} do
    expired = [{"LAGRANGE_SEATDISK_SECONDS", "0"}]
    {[first], _} = collect(dir, bin, expired)
    grow(clone)
    {[second], out} = collect(dir, bin, expired)

    bytes = fn line -> line |> String.split(" ") |> Enum.at(1) |> String.to_integer() end
    assert du_calls(dir) == 2, out
    assert bytes.(second) - bytes.(first) >= 50_000
  end

  @tag scenario: "deployment/FR-2637/S1"
  test "the pass walks no seat and leaves the disk mode's lines standing", %{
    tmp_dir: dir,
    bin: bin
  } do
    {[line], _} = collect(dir, bin)
    units = Path.join(dir, "units")

    assert {out, 0} = run(dir, bin, [{"LAGRANGE_SEATDISK_SECONDS", "0"}], [units, "gate"])

    assert du_calls(dir) == 1, out
    assert File.read!(Path.join(units, "seatdisk-gate.txt")) == line <> "\n"
    assert File.exists?(Path.join(units, "heartbeat.txt"))
  end
end
