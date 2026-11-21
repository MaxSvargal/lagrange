# protects: coding-loop/FR-643 build output a commit adds is one agent-owned finding naming its paths
defmodule Lagrange.Loop.CheckBuildOutputTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Finish

  @build "apps/a/test/support/pkg/_build/test/lib/pkg/ebin/pkg.app"

  @tag scenario: "coding-loop/FR-643/S1"
  test "a fixture's build in a task commit fails the check", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 First"])}})

    {{:ok, _outcome, loop}, _} =
      run_loop(root, ["c"], [%{write: %{@build => "{application, pkg, []}.", "lib/a.ex" => "a"}}])

    assert [%{data: %{"passed" => false, "findings" => [finding]}} | _] = events(loop, "check")
    assert finding["owner"] in ["agent", :agent]
    assert finding["message"] =~ @build
    refute finding["message"] =~ "lib/a.ex"
  end

  test "build directories match at any depth, and .beam files anywhere" do
    paths = [
      "_build/test/x.beam",
      "apps/a/deps/b/mix.exs",
      "assets/node_modules/p/index.js",
      "lib/x.beam",
      "lib/deps.ex",
      "lib/a.ex"
    ]

    assert %{owner: :agent, message: message} = Finish.build_output(paths)

    for p <- Enum.take(paths, 4), do: assert(message =~ p)
    refute message =~ "lib/deps.ex"
    refute message =~ "lib/a.ex"
    assert Finish.build_output(["lib/a.ex"]) == nil
  end
end
