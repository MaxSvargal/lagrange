defmodule Lagrange.Loop.StatusTest do
  # guards: the loop's settings load as a gatehouse section, and status in
  # one repository lists only that repository's runs.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Status

  test "the loop: section loads through the gatehouse config the gates read", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[repairs: 3, batch_tasks: 2]")

    loop = Gatehouse.Config.read(root)[:loop]
    assert loop[:repairs] == 3
    assert loop[:batch_tasks] == 2
    assert loop[:gate] == "precommit"
    assert get_in(loop, [:models, :coder, :contained, :model]) == "opus"
  end

  test "status in each of two repositories lists only its own runs", %{dir: dir} do
    one = repo!(Path.join(dir, "one"), %{"alpha" => %{tasks: tasks(["1.1 One"])}})
    two = repo!(Path.join(dir, "two"), %{"beta" => %{tasks: tasks(["1.1 Two"])}})
    {{:ok, :converged, _}, _} = run_loop(one, ["alpha"], [%{write: %{"lib/a.ex" => "a"}}])
    {{:ok, :converged, _}, _} = run_loop(two, ["beta"], [%{write: %{"lib/b.ex" => "b"}}])

    assert Status.report(one) =~ "alpha"
    refute Status.report(one) =~ "beta"
    assert Status.report(two) =~ "beta"
    refute Status.report(two) =~ "alpha"
  end
end
