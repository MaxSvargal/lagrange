defmodule Mix.Tasks.GatehouseHeavyRoomTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1433, `mix gatehouse.heavy room` answers whether new work may start on the reading every gate
  # admits by, and takes, joins and writes nothing

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # 14 CPUs at 1.5 per CPU: a ceiling of 21.
  defp fourteen(dir) do
    context = queue(dir)
    %{context | env: context.env ++ [{"GATEHOUSE_SEAT_CPUS", "14"}]}
  end

  defp load_file(context, text), do: File.write!(Path.join(context.dir, "loadavg"), text <> "\n")

  defp files(dir) do
    dir
    |> Path.join("**")
    |> Path.wildcard(match_dot: true)
    |> Enum.reject(&String.contains?(&1, "/.git/"))
    |> Enum.map(&{&1, File.stat!(&1).mtime})
    |> Enum.sort()
  end

  describe "testing/FR-1433/S1" do
    @describetag scenario: "testing/FR-1433/S1"

    test "an over-loaded Mac holds a fourth agent", %{tmp_dir: dir} do
      context = fourteen(dir)
      load_file(context, "19.50 28.00 27.00 3/900 1234")
      before = files(dir)

      {out, 75} = heavy(context, ["room", "--running", "3"])

      assert out =~ "held: load 28 over ceiling 21 (one minute 19.5)", out
      assert files(dir) == before
    end

    test "a load equal to the ceiling holds", %{tmp_dir: dir} do
      context = fourteen(dir)
      load_file(context, "21.00 21.00 21.00 3/900 1234")

      {out, 75} = heavy(context, ["room", "--running", "1"])

      assert out =~ "held: load 21 over ceiling 21 (one minute 21)", out
    end

    test "a missing --running counts as one running", %{tmp_dir: dir} do
      context = fourteen(dir)
      load_file(context, "28.00 28.00 28.00 3/900 1234")

      {out, 75} = heavy(context, ["room"])

      assert out =~ "held: load 28 over ceiling 21", out
    end
  end

  describe "testing/FR-1433/S2" do
    @describetag scenario: "testing/FR-1433/S2"

    test "under the ceiling there is room", %{tmp_dir: dir} do
      context = fourteen(dir)
      load_file(context, "10.00 12.00 11.00 3/900 1234")

      {out, 0} = heavy(context, ["room", "--running", "3", "--json"])

      answer = out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()

      assert %{"room" => true, "five" => 12.0, "one" => 10.0, "ceiling" => 21.0} = answer
      assert %{"cpus" => 14, "running" => 3} = answer

      {line, 0} = heavy(context, ["room", "--running", "3"])
      assert line =~ "room: load 12 under ceiling 21", line
    end

    test "an unreadable load answers room and says so", %{tmp_dir: dir} do
      context = fourteen(dir)
      load_file(context, "unreadable")

      {out, 0} = heavy(context, ["room", "--running", "3"])

      assert out =~ "room: the load could not be read", out
    end
  end

  describe "testing/FR-1433/S3" do
    @describetag scenario: "testing/FR-1433/S3"

    test "nothing running always has room", %{tmp_dir: dir} do
      context = fourteen(dir)
      load_file(context, "60.00 60.00 60.00 3/900 1234")

      {out, 0} = heavy(context, ["room", "--running", "0"])

      assert out =~ "room: nothing running", out
      refute out =~ "held", out
    end
  end

  describe "testing/FR-9330/S3" do
    @describetag scenario: "testing/FR-9330/S3"

    test "room holds a start on IO pressure under the load ceiling", %{tmp_dir: dir} do
      context = fourteen(dir)
      load_file(context, "10.00 12.00 11.00 3/900 1234")
      proc = Path.join(dir, "proc")
      File.mkdir_p!(Path.join(proc, "pressure"))

      File.write!(
        Path.join(proc, "pressure/io"),
        "some avg10=17.40 avg60=21.37 avg300=30.08 total=1\nfull avg10=8.34 avg60=11.76 avg300=18.03 total=1\n"
      )

      context = %{context | env: context.env ++ [{"GATEHOUSE_PROC", proc}]}

      {out, 75} = heavy(context, ["room", "--kind", "gate"])
      assert out =~ "held: io pressure 11.76 at or over 10.0 (full avg60)", out
      refute out =~ "one minute", out

      {out, status} = heavy(context, ["room", "--kind", "nap"])
      assert status != 0
      assert out =~ "--kind is one of", out
    end
  end
end
