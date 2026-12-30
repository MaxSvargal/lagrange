defmodule Gatehouse.Tests.PartsTest do
  @moduledoc """
  A selection planned longer than the time left says so before the start and runs in parts that
  each fit, one here and one on each other host's seat with room (testing/FR-12281).
  """
  # protects: testing/FR-12281: a gate that starts a selection it cannot end and is stopped at its wall with no word before
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Remote
  alias Gatehouse.Tests.{Lanes, Parts, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @moduledoc false
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"a", "a", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  @seat %{name: "far", host: "gate@far", repo: "proj", remote: "server"}
  @free %{"cpus" => 16, "load" => 1, "ceiling" => 24, "held" => [], "heavy_seats" => 1}

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    File.mkdir_p!(Path.join(root, "a/test"))

    File.write!(Path.join(root, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "parts-test-passes"]]
    """)

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    {:ok, root: root}
  end

  # Files of the given seconds, planned on one lane with `left` seconds before the wall.
  defp cut(root, seconds, left, opts) do
    tests =
      for {s, i} <- Enum.with_index(seconds, 1) do
        test = "a/test/t#{i}_test.exs"
        File.write!(Path.join(root, test), "defmodule T#{i} do\nend\n")
        Store.record_duration(Store.default(root), test, :plain, s * 1000, 1.0)
        test
      end

    selection = %{tests: tests, machine_global: MapSet.new(), ranks: %{}, run: nil}
    until = left && Integer.to_string(System.os_time(:second) + left)
    env = %{"GATEHOUSE_SEAT_CPUS" => "16", "GATEHOUSE_RERUNS_UNTIL" => until}

    Config.with_scoped(:env, env, fn ->
      Config.with_scoped(:loadavg, 1, fn ->
        Lanes.affected_lanes(Table, root, selection, cap: 1)
        lines()
        {Parts.cut(selection, root, opts), Enum.join(lines(), "\n")}
      end)
    end)
  end

  defp far(report \\ @free), do: [seats: [@seat], report: fn _seat -> {:ok, report} end]

  defp lines(acc \\ []) do
    receive do
      {:mix_shell, :info, [line]} -> lines([line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  test "a selection that fits, or a run with no wall, is not cut", %{root: root} do
    assert {nil, ""} = cut(root, [100, 100], 1000, far())
    assert {nil, ""} = cut(root, [100, 100], nil, far())
  end

  @tag scenario: "testing/FR-12281/S1"
  test "a longer one is said and cut into parts that each fit", %{root: root} do
    assert {%{here: here, parts: [{@seat, there}]}, said} =
             cut(root, [400, 300, 300, 200], 650, far())

    assert said =~ ~r/longer than the wall: about 1200 s .* 6\d\d s left before/
    assert said =~ "cut into 2 parts: 2 files here, 2 files on far"
    assert Enum.sort(here ++ there) == for(i <- 1..4, do: "a/test/t#{i}_test.exs")
    ms = %{"1" => 400, "2" => 300, "3" => 300, "4" => 200}

    for part <- [here, there],
        do: assert(part |> Enum.map(&ms[String.at(&1, 8)]) |> Enum.sum() <= 650)
  end

  @tag scenario: "testing/FR-12281/S2"
  test "with no seat free all of it runs here, and the line says why", %{root: root} do
    busy = %{@free | "held" => [%{"kind" => "prepush"}]}
    assert {nil, said} = cut(root, [400, 400], 500, far(busy))
    assert said =~ "no seat of another host takes a part (far has no room)"

    silent = [seats: [@seat], report: fn _seat -> {:error, "does not answer"} end]
    assert {nil, said} = cut(root, [400, 400], 500, silent)
    assert said =~ "(far does not answer)"
  end

  @tag scenario: "testing/FR-12281/S3"
  test "a file longer than the wall alone is named and stays here", %{root: root} do
    assert {%{here: here, parts: [{_seat, _files}]}, said} =
             cut(root, [900, 400, 400], 500, far())

    assert "a/test/t1_test.exs" in here
    assert said =~ "1 files of 900 s fit no part and run here too, the longest a/test/t1_test.exs"
  end

  describe "run/4" do
    @cut %{here: ["h"], parts: [{@seat, ["f"]}]}

    defp local(files, turn) do
      send(self(), {:local, files, turn})
      :ok
    end

    test "a green part leaves the local result", %{root: root} do
      submit = fn @seat, ["f"] -> {{:ran, 0, @seat}, "out"} end
      assert Parts.run(@cut, root, &local/2, submit: submit) == :ok
      assert_received {:local, ["h"], :first}
      refute_received {:local, _, :refused}
    end

    @tag scenario: "testing/FR-12281/S4"
    test "a red part fails the step with its output", %{root: root} do
      submit = fn _seat, _files -> {{:ran, 2, @seat}, "1) test it broke"} end

      assert_raise Mix.Error, ~r/test parts failed: far exit 2/, fn ->
        Parts.run(@cut, root, &local/2, submit: submit)
      end

      assert Enum.join(lines()) =~ "1) test it broke"
    end

    @tag scenario: "testing/FR-12281/S4"
    test "a part its seat did not start runs here", %{root: root} do
      submit = fn _seat, _files -> {{:unavailable, ["far: exit 75"]}, ""} end
      assert Parts.run(@cut, root, &local/2, submit: submit) == :ok
      assert_received {:local, ["h"], :first}
      assert_received {:local, ["f"], :refused}
    end

    test "a red local part stops the others", %{root: root} do
      test = self()

      submit = fn _seat, _files ->
        send(test, {:part, self()})
        Process.sleep(:infinity)
      end

      local = fn _files, _turn ->
        assert_receive {:part, pid}, 5_000
        send(test, {:ref, Process.monitor(pid)})
        Mix.raise("red")
      end

      assert_raise Mix.Error, "red", fn -> Parts.run(@cut, root, local, submit: submit) end
      assert_received {:ref, ref}
      assert_receive {:DOWN, ^ref, :process, _pid, _reason}, 5_000
    end
  end

  @tag scenario: "testing/FR-1437/S3"
  test "a local-only run gives other seats to parts alone, where the host allows it",
       %{root: root, tmp_dir: tmp} do
    file = Path.join(tmp, "seats.exs")
    File.write!(file, ~s([proj: [far: [host: "gate@203.0.113.9"]]]))

    seats = fn parts, opts ->
      env = %{
        "GATEHOUSE_HEAVY_SEATS" => file,
        "GATEHOUSE_LOCAL_ONLY" => "1",
        "GATEHOUSE_PARTS" => parts
      }

      Config.with_scoped(:env, env, fn -> Enum.map(Remote.seats(root, opts), & &1.name) end)
    end

    assert seats.("1", parts: true) == ["far"]
    assert seats.(nil, parts: true) == []
    assert seats.("1", []) == []
  end

  test "a numbered seat clone takes its repository's seats", %{tmp_dir: tmp} do
    file = Path.join(tmp, "seats.exs")
    File.write!(file, ~s([proj: [far: [host: "gate@203.0.113.9"]]]))
    clone = Path.join(tmp, "proj-2")
    File.mkdir_p!(clone)
    File.write!(Path.join(clone, ".gatehouse.exs"), "[]")

    Config.with_scoped(
      :env,
      %{"GATEHOUSE_HEAVY_SEATS" => file, "GATEHOUSE_LOCAL_ONLY" => nil},
      fn ->
        assert [%{name: "far", repo: "proj"}] = Remote.seats(clone, parts: true)
      end
    )
  end
end
