defmodule Lagrange.Loop.PreflightTest do
  # protects: the loop refuses a start that cannot finish before any coder
  # turn: a forbidden variable named without its value; a red base is no
  # reason to refuse.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Log

  @pre [validate: &__MODULE__.valid/2]

  def valid(_root, _change), do: :ok

  @tag scenario: "coding-loop/FR-021/S1"
  test "a forbidden variable is named, never its value, and no coder turn runs", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: ~s([forbidden_env: ["PROD_*"]]))

    env = %{"PROD_DATABASE_URL" => "ecto://secret-value@prod", "HOME" => "/home/x"}

    {{:refused, [reason]}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: env)

    assert reason =~ "PROD_DATABASE_URL"
    refute reason =~ "secret-value"
    assert ScriptedAgent.requests(script) == []
    {:ok, log} = Log.text(root)
    assert log =~ "refused_start"
    refute log =~ "secret-value"
  end

  @tag scenario: "coding-loop/FR-021/S2"
  test "a red base is not graded before the first turn and refuses nothing", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/old.ex" => "RED"})
    base = git!(root, ["rev-parse", "main^{tree}"])

    {{:ok, _, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert [_ | _] = ScriptedAgent.requests(script)
    refute_received {:check, "prepush", _, ^base}
  end

  @tag scenario: "coding-loop/FR-021/S3"
  test "a critical change whose finish names no mutation run refuses", %{dir: dir} do
    change = %{tasks: tasks(["1.1 One"]), radius: "critical"}

    root =
      repo!(dir, %{"c" => change},
        config: ~s([finish: [critical: ["mix gatehouse.openspec.check"]]])
      )

    {{:refused, [reason]}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert reason =~ "finish: [critical:]"
    assert reason =~ "gatehouse.mutate"
    assert ScriptedAgent.requests(script) == []

    with_mutants =
      repo!(Path.join(dir, "b"), %{"c" => change},
        config: ~s([finish: [critical: ["mix gatehouse.mutate --diff"]]])
      )

    {{:ok, :converged, _}, _} =
      run_loop(with_mutants, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})
  end
end
