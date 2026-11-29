# protects: coding-loop/FR-645 a product's prepare: commands run after compile when a slot is prepared, and a changed list prepares the slot again
defmodule Lagrange.Loop.WorktreePrepareStepsTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Slot, Worktree}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  @lock ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)

  setup %{dir: dir} do
    root = repo!(dir, %{}, files: %{"mix.lock" => @lock, ".gitignore" => "/deps/\n/_build/\n"})
    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: nil}
    {:ok, root: root, pool: pool}
  end

  defp stub(test) do
    fn ["mix" | args], _dir, _env ->
      send(test, {:mix, args})
      {"", 0}
    end
  end

  defp ran do
    receive do
      {:mix, args} -> [args | ran()]
    after
      0 -> []
    end
  end

  defp take(root, pool, prepare) do
    steps = Config.validate(prepare: prepare)[:prepare]

    Worktree.create(root, "unused", "loop/c/#{System.unique_integer([:positive])}", "main",
      slots: pool,
      owner: Ecto.UUID.generate(),
      cmd: stub(self()),
      steps: steps
    )
  end

  defp sources(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "prepared")
    |> Ash.read!()
    |> Enum.sort_by(& &1.inserted_at, DateTime)
    |> Enum.map(& &1.data["source"])
  end

  @tag scenario: "coding-loop/FR-645/S1"
  test "a cold slot runs the product's commands after compile", %{root: root, pool: pool} do
    assert {:ok, _slot} = take(root, pool, [["assets.build"]])

    assert ran() == [["deps.get"], ["compile"], ["gatehouse.githooks"], ["assets.build"]]
  end

  @tag scenario: "coding-loop/FR-645/S2"
  test "a slot prepared under another list is prepared again", %{root: root, pool: pool} do
    assert {:ok, slot} = take(root, pool, [])
    refute ["assets.build"] in ran()
    :ok = Slot.return(slot, "main")

    assert {:ok, ^slot} = take(root, pool, [])
    :ok = Slot.return(slot, "main")
    assert {:ok, ^slot} = take(root, pool, [["assets.build"]])

    assert ["assets.build"] in ran()
    assert sources(root) == ["cold", "slot", "cold"]
  end

  test "prepare: defaults to none and takes only lists of arguments" do
    assert Config.validate([])[:prepare] == []

    assert_raise ArgumentError, ~r/prepare/, fn -> Config.validate(prepare: ["assets.build"]) end
  end
end
