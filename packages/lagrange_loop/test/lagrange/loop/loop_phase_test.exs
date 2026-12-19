defmodule Lagrange.Loop.LoopPhaseTest do
  @moduledoc "The live loop exposes who holds the turn (coding-loop/FR-724)."
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Loop
  require Ash.Query

  @tag scenario: "coding-loop/FR-724/S5"
  test "the coder and the gate see their own phase", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    boot = Ash.create!(Loop, %{repo_root: dir, changes: ["other"]}, action: :start)
    assert boot.phase == :boot
    assert %DateTime{} = boot.phase_at
    test = self()

    observe = fn name ->
      [loop] = Loop |> Ash.Query.filter(repo_root == ^root and is_nil(outcome)) |> Ash.read!()
      send(test, {name, Map.get(loop, :phase), Map.get(loop, :phase_at)})
    end

    step = %{write: %{"lib/a.ex" => "a"}, run: fn _ -> observe.(:coder) end}

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c"], [step],
        check: fn worktree, _, _, _ ->
          observe.(:check)
          check(worktree)
        end
      )

    assert_received {:coder, :turn, %DateTime{} = start}
    assert_received {:check, :gate, %DateTime{} = checked}
    assert DateTime.compare(checked, start) != :lt
  end
end
