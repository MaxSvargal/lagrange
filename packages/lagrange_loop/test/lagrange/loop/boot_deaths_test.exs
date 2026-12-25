# protects: coding-loop/FR-12293 runs that die in boot on one cause are one critical item within a
# tick, cost one probe start per tick, and the item closes when a run passes boot.
defmodule Lagrange.Loop.BootDeathsTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Item, Loop, LoopMove}

  @changes Map.new(
             ~w(a b c),
             &{&1, planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}
           )

  defp died!(root, tail) do
    n = System.unique_integer([:positive])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["gone-#{n}"], base: "main", kind: "code"},
        action: :start
      )

    unit = "lagrange-loop-" <> String.slice(loop.id, 0, 8)
    data = %{"unit" => unit, "tail" => tail <> "\n#{unit}.service: Consumed #{n}ms CPU time.\n"}

    Ash.create!(Event, %{loop_id: loop.id, repo_root: root, kind: "orphaned", data: data},
      action: :record
    )

    LoopMove.finish(loop, :failed)
    unit
  end

  defp open(root) do
    Item
    |> Ash.Query.filter(repo_root == ^root and key == "boot:runs" and is_nil(closed_at))
    |> Ash.Query.load(:severity)
    |> Ash.read!()
  end

  defp starts(decision), do: decision.start |> List.flatten() |> Enum.sort()

  @tag scenario: "coding-loop/FR-12293/S1"
  test "two deaths on one cause are one critical item and one probe a tick", %{dir: dir} do
    root = repo!(dir, @changes)
    died!(root, "** (Mix) no lagrange_loop at /srv/seat-1/packages (pid 411)")
    unit = died!(root, "** (Mix) no lagrange_loop at /srv/seat-2/packages (pid 97)")

    first = tick(root)

    assert [%{severity: "critical", addressee: "orchestrator", reason: reason}] = open(root)
    assert reason =~ "2 runs died in boot"
    assert reason =~ unit
    assert reason =~ "no lagrange_loop at /srv/seat-2/packages"
    assert [probed] = starts(first)
    held = for {c, why} <- first.waiting, why =~ "died in boot", do: c
    assert Enum.sort([probed | held]) == ["a", "b", "c"]

    assert starts(tick(root)) == []
    assert [_] = open(root)

    [loop] = first.loops
    Ash.update!(loop, %{phase: :turn, phase_at: DateTime.utc_now()}, action: :phase)

    assert length(starts(tick(root))) == 2
    assert open(root) == []
  end

  @tag scenario: "coding-loop/FR-12293/S2"
  test "one death, or two on two causes, hold nothing", %{dir: dir} do
    root = repo!(dir, @changes)
    died!(root, "** (Mix) one")
    died!(root, "** (Mix) another")

    assert length(starts(tick(root))) == 3
    assert open(root) == []
  end
end
