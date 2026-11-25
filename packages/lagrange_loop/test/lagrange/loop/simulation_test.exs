defmodule Lagrange.Loop.SimulationTest do
  # protects: coding-loop/FR-307 the loop's simulation bounds each incident's spend, parks, prompts and live loops
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.World

  alias Lagrange.Loop.Test.World

  @one %{"c" => planned("status: approved\n", %{spec: nil})}

  defp short(loop), do: String.slice(loop.id, 0, 8)

  @tag scenario: "coding-loop/FR-307/S3"
  test "checker: a watch that starts a live change again fails naming the change and both loops",
       %{dir: dir} do
    w = step(World.new(dir, @one, block: ["c"], watch: :every))
    assert [_] = Map.keys(w.blocked)

    error = assert_raise ExUnit.AssertionError, fn -> step(w) end
    assert [second, first] = loops(w.root)
    assert error.message =~ "after tick 2: change c has 2 live loops"
    assert error.message =~ short(first)
    assert error.message =~ short(second)
  end

  defp live!(w, change) do
    Ash.create!(
      Lagrange.Loop.Store.Loop,
      %{repo_root: w.root, changes: [change], base: "main", kind: "code"},
      action: :start
    )
  end

  @tag scenario: "coding-loop/FR-307/S3"
  test "checker: two live loops of one change fail, of two changes hold", %{dir: dir} do
    w = World.new(dir, %{})
    live!(w, "a")
    live!(w, "b")
    assert World.check!(w, %{}) == :ok

    live!(w, "a")
    error = assert_raise ExUnit.AssertionError, fn -> World.check!(w, %{}) end
    assert error.message =~ "change a has 2 live loops"
  end

  @tag scenario: "coding-loop/FR-307/S3"
  test "checker: the tokens the scripted agents reported over the bound fail the tick", %{
    dir: dir
  } do
    w = World.new(dir, @one, bound: 1000)
    error = assert_raise ExUnit.AssertionError, fn -> step(w) end

    assert error.message =~
             ~r/after tick 1: the coder reported \d+ tokens since the scenario began, over its bound 1000/
  end
end
