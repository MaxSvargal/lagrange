defmodule Gatehouse.HeavyLoadWindowTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1409, admission compares the five-minute load with the ceiling

  import Gatehouse.HeavyQueueFixture

  alias Gatehouse.HeavyRun.Seat

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # 16 CPUs at 1.5 per CPU: a ceiling of 24.
  defp sixteen(dir) do
    context = queue(dir)
    %{context | env: context.env ++ [{"GATEHOUSE_SEAT_CPUS", "16"}]}
  end

  defp load_file(context, text), do: File.write!(Path.join(context.dir, "loadavg"), text <> "\n")

  describe "testing/FR-1409/S1" do
    @describetag scenario: "testing/FR-1409/S1"

    test "a one-minute burst over the ceiling does not hold the run", %{tmp_dir: dir} do
      context = sixteen(dir)
      load_file(context, "26.10 22.40 21.00 3/900 1234")
      enqueue(context, "A")
      release(assert_started("A", 60_000))
    end
  end

  describe "testing/FR-1409/S2" do
    @describetag scenario: "testing/FR-1409/S2"

    test "a one-minute dip under the ceiling does not admit the run", %{tmp_dir: dir} do
      context = sixteen(dir)
      load_file(context, "20.00 25.30 23.00 3/900 1234")
      enqueue(context, "A")
      refute_started(3_000)

      {status, 0} = heavy(context, ["status"])
      assert status =~ "waiting: load 25.3 over ceiling 24 (one minute 20)", status

      report = seat(context)
      assert report["load"] == 25.3
      assert report["load_one_minute"] == 20.0
    end
  end

  describe "testing/FR-1409/S3" do
    @describetag scenario: "testing/FR-1409/S3"

    # The parser the `sysctl -n vm.loadavg` branch reads, fed the macOS text through the file seam.
    test "the macOS figure reads the middle number for admission", %{tmp_dir: dir} do
      file = Path.join(dir, "loadavg")
      File.write!(file, "{ 26.10 22.40 21.00 }\n")
      Gatehouse.Config.put_scoped(:loadavg, nil)
      Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_LOADAVG" => file})

      assert Seat.load() == 22.4
      assert Seat.one_minute() == 26.1
      assert Seat.loads() == %{one: 26.1, five: 22.4}
    end

    test "a number sets both figures" do
      Gatehouse.Config.put_scoped(:loadavg, 7)
      assert Seat.loads() == %{one: 7.0, five: 7.0}
    end
  end
end
