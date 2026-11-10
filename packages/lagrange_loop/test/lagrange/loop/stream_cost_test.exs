# protects: coding-loop/FR-031 a stream that spends without converging is held until resume --stream
defmodule Lagrange.Loop.StreamCostTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Store.{Event, Hold}

  defp event!(root, change, kind, data) do
    data = Map.put_new(data, "stream", change)

    Ash.create!(Event, %{repo_root: root, change: change, kind: kind, data: data},
      action: :record
    )
  end

  defp closed!(root, change, n, tokens, extra \\ %{}),
    do:
      for(
        i <- 1..n,
        do:
          event!(
            root,
            change,
            "closed",
            Map.merge(%{"task" => "1.#{i}", "tokens" => tokens}, extra)
          )
      )

  defp parked!(root, change, n, extra),
    do:
      for(
        i <- 1..n,
        do:
          event!(
            root,
            change,
            "verdict",
            Map.merge(%{"task" => "9.#{i}", "verdict" => "waiting"}, extra)
          )
      )

  defp loop!(root, args),
    do:
      File.cd!(root, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end)

  defp active(root) do
    Hold |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and is_nil(&1.lifted_at)))
  end

  @tag scenario: "coding-loop/FR-031/S1"
  test "an expensive stream is held naming the median and the ceiling, other streams still start",
       %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "next" => planned("status: approved\nstream: spender\n"),
          "other" => planned("status: approved\nstream: frugal\n")
        },
        config: "[cost_ceiling: 400_000]"
      )

    closed!(root, "gone", 10, 520_000, %{"stream" => "spender"})
    held = tick(root)

    assert held.start == [["other"]]
    assert [{"next", reason}] = held.waiting
    assert reason =~ "520000" and reason =~ "400000"
    assert [%{target: "stream:spender"}] = active(root)
  end

  @tag scenario: "coding-loop/FR-031/S2"
  test "a stream that parks four of its last ten tasks is held naming 0.4 and 0.3", %{dir: dir} do
    root =
      repo!(dir, %{"next" => planned("status: approved\nstream: parky\n")})

    closed!(root, "gone", 6, 1000, %{"stream" => "parky"})
    parked!(root, "gone", 4, %{"stream" => "parky"})
    held = tick(root)

    assert held.start == []
    assert [{"next", reason}] = held.waiting
    assert reason =~ "0.4" and reason =~ "0.3"
  end

  @tag scenario: "coding-loop/FR-031/S3"
  test "with no cost_ceiling a change with no stream holds nothing on its tokens", %{dir: dir} do
    root =
      repo!(dir, %{"next" => planned("status: approved\n")})

    closed!(root, "next", 10, 900_000)

    assert tick(root).start == [["next"]]
    assert active(root) == []
  end

  @tag scenario: "coding-loop/FR-031/S1"
  test "only resume --stream lifts the hold, and the window starts again after it", %{dir: dir} do
    root =
      repo!(dir, %{"next" => planned("status: approved\nstream: parky\n")})

    parked!(root, "next", 10, %{"stream" => "parky"})
    assert tick(root).start == []
    assert tick(root).start == []
    assert loop!(root, ["resume"]) =~ "lifted 0"
    assert tick(root).start == []

    assert loop!(root, ["resume", "--stream", "parky", "--by", "person"]) =~ "lifted 1"
    assert tick(root).start == [["next"]]
  end

  test "a stream never lifted reads its window without comparing to nil", %{dir: dir} do
    root = repo!(dir, %{"next" => planned("status: approved\nstream: quiet\n")})
    closed!(root, "next", 3, 100, %{"stream" => "quiet"})

    warnings = ExUnit.CaptureIO.capture_io(:stderr, fn -> tick(root) end)

    refute warnings =~ "Comparing values with `nil`"
  end

  test "a window shorter than cost_window holds nothing, however costly", %{dir: dir} do
    root =
      repo!(dir, %{"next" => planned("status: approved\n")}, config: "[cost_ceiling: 10]")

    closed!(root, "next", 9, 1_000_000)
    assert tick(root).start == [["next"]]
    assert active(root) == []
  end

  test "no converged task in the window: the parked share decides and nothing divides by zero",
       %{dir: dir} do
    root =
      repo!(dir, %{"next" => planned("status: approved\n")}, config: "[cost_ceiling: 10]")

    parked!(root, "next", 3, %{})
    event!(root, "next", "turn", %{"task" => "5.1", "tokens" => 9_000_000})
    assert tick(root).start == [["next"]]

    parked!(root, "next", 7, %{"stream" => "next"})
    assert tick(root).start == []
  end

  test "the median is of converged tasks only and an even window averages its middle two",
       %{dir: dir} do
    root =
      repo!(dir, %{"next" => planned("status: approved\n")}, config: "[cost_ceiling: 500]")

    closed!(root, "next", 5, 100)

    for i <- 1..5,
        do: event!(root, "next", "closed", %{"task" => "3.#{i}", "tokens" => 900})

    event!(root, "next", "turn", %{"task" => "4.1", "tokens" => 9_000_000})
    assert tick(root).start == [["next"]]
  end
end
