# protects: coding-loop/FR-10241 the converged-to-landed ratio over 6 h shows in status and alerts under 0.8
defmodule Lagrange.Loop.LandRatioTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.LandRatio
  alias Lagrange.Loop.Store.{Event, Item}

  defp record(root, kind, n) do
    for _ <- 1..n//1,
        do: Ash.create!(Event, %{repo_root: root, kind: kind, data: %{}}, action: :record)
  end

  defp open(root) do
    Item
    |> Ash.Query.filter(repo_root == ^root and kind == "land_ratio" and is_nil(closed_at))
    |> Ash.read!()
  end

  test "coding-loop/FR-10241/S1 a ratio under 0.8 opens one item, a recovered one closes it",
       %{dir: dir} do
    root = Path.join(dir, "repo")
    now = DateTime.add(DateTime.utc_now(), 60)
    record(root, "closed", 5)
    record(root, "landed", 1)
    record(root, "task_landed", 1)

    assert LandRatio.figures(root, now) == %{converged: 5, landed: 2, ratio: 0.4}

    assert LandRatio.line(LandRatio.figures(root, now)) ==
             "landing: 2 landed of 5 converged in 6 h, ratio 0.4 (floor 0.8)"

    assert LandRatio.check(root, [], now) == :low
    assert LandRatio.check(root, [], now) == :low
    assert [%{reason: reason}] = open(root)
    assert reason =~ "ratio 0.4"

    record(root, "task_landed", 2)
    assert LandRatio.check(root, [], now) == :ok
    assert open(root) == []
  end

  test "coding-loop/FR-10241/S2 a window with no converged run is no alert", %{dir: dir} do
    root = Path.join(dir, "repo")
    assert LandRatio.figures(root, DateTime.utc_now()) == %{converged: 0, landed: 0, ratio: nil}
    assert LandRatio.check(root, [], DateTime.utc_now()) == :ok
  end
end
