defmodule Lagrange.Loop.HealthPass.SeatDiskTest do
  # protects: coding-loop/FR-2241 a lane-gate seat directory over its size bound or
  # with aborted-fetch garbage over its garbage bound is one seatdisk:PATH alert
  # naming both figures and both bounds, and a seat the collector could not read
  # alerts too
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass
  alias Lagrange.Loop.HealthPass.SeatDisk

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1_073_741_824
  @mib 1_048_576

  defp units!(dir, lines) do
    File.write!(Path.join(dir, "seatdisk-gate.txt"), Enum.join(lines, "\n") <> "\n")
    dir
  end

  defp findings(dir), do: SeatDisk.findings(dir, HealthPass.limits())

  @tag scenario: "coding-loop/FR-2241/S1"
  test "a seat over either bound alerts and one under both does not", %{tmp_dir: dir} do
    units!(dir, [
      "seat #{25 * @gib} 0 /home/gate/lane-gate/big",
      "seat #{2 * @gib} #{2 * @gib} /home/gate/lane-gate/garbage",
      "seat #{2 * @gib} #{10 * @mib} /home/gate/lane-gate/fine"
    ])

    found = findings(dir)

    assert Enum.map(found, & &1.key) == [
             "seatdisk:/home/gate/lane-gate/big",
             "seatdisk:/home/gate/lane-gate/garbage"
           ]

    [big, garbage] = found
    assert big.cause =~ "25.0 GiB"
    assert big.cause =~ "20 GiB"
    assert garbage.cause =~ "2048 MiB of aborted-fetch garbage"
    assert garbage.cause =~ "1024 MiB"
  end

  @tag scenario: "coding-loop/FR-2241/S2"
  test "a seat the collector could not read alerts with its reason", %{tmp_dir: dir} do
    units!(dir, ["unread /home/gate/lane-gate/x du failed"])

    assert [%{key: "seatdisk:/home/gate/lane-gate/x", cause: cause}] = findings(dir)
    assert cause =~ "du failed"
  end

  test "no collector directory, or no seat file, finds nothing", %{tmp_dir: dir} do
    assert SeatDisk.findings(nil, HealthPass.limits()) == []
    assert findings(dir) == []
  end
end
