# protects: coding-loop/FR-837 a slot's liveness is read from its hold file by `ps -p` and the start time, so a taker of another account counts as live and a recycled pid does not
defmodule Lagrange.Loop.SlotLiveTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Slot

  @root? System.cmd("id", ["-u"]) |> elem(0) |> String.trim() == "0"

  setup %{dir: dir} do
    {:ok, slot: Path.join(dir, "1")}
  end

  defp start_of(pid) do
    {out, 0} =
      System.cmd("ps", ["-o", "lstart=", "-p", pid], env: [{"LC_ALL", "C"}, {"TZ", "UTC"}])

    out |> String.split() |> Enum.join(" ")
  end

  @tag scenario: "coding-loop/FR-837/S1"
  @tag skip: if(@root?, do: "runs as root, which reads /proc/1/cwd")
  test "a taker of another account counts as live", %{slot: slot} do
    File.write!(slot <> ".hold", "1 #{start_of("1")}")

    assert {:error, _} = File.read_link("/proc/1/cwd")
    assert Slot.live?(slot)
  end

  @tag scenario: "coding-loop/FR-837/S2"
  test "a recycled pid does not hold a slot", %{slot: slot} do
    pid = System.pid()
    File.write!(slot <> ".hold", "#{pid} Thu Jan 1 00:00:00 1970")

    refute Slot.live?(slot)

    Slot.hold(slot, pid)
    assert Slot.live?(slot)
  end
end
