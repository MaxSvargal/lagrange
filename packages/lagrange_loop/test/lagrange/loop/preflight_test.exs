defmodule Lagrange.Loop.PreflightTest do
  # protects: the loop refuses a start that cannot finish before any coder
  # turn: a forbidden variable named without its value, a red base graded
  # by the finish gate.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Git, Log}

  @pre [validate: &__MODULE__.valid/2, prepare: false]

  def valid(_root, _change), do: :ok

  def finish(_dir) do
    send(self(), :base_finish)
    %{passed: true, findings: []}
  end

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
  test "a red base under the finish gate refuses naming its findings", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/old.ex" => "RED"})

    {{:refused, [reason]}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert reason =~ "is red: the finish gate prepush fails"
    assert reason =~ "lib/old.ex:1 RED marker"
    assert ScriptedAgent.requests(script) == []
    assert_received {:check, "prepush", "main", _}
    refute_received {:check, "precommit", _, _}
  end

  @tag scenario: "coding-loop/FR-239/S1"
  test "a base equal to origin/green skips the finish gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/old.ex" => "RED"})
    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])

    out =
      capture_io(fn ->
        assert {{:ok, _, _}, _} =
                 run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
                   preflight: @pre ++ [finish: &__MODULE__.finish/1],
                   env: %{}
                 )
      end)

    assert out =~ "already proven by green; finish gate skipped"
    refute_received :base_finish
  end

  @tag scenario: "coding-loop/FR-239/S2"
  test "a recorded pass at the base skips the finish gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/old.ex" => "RED"})
    write!(root, "_build/prepush.passed", "prepush\t#{Git.commit(root, "main")}\t1\n")

    out =
      capture_io(fn ->
        assert {{:ok, _, _}, _} =
                 run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
                   preflight: @pre ++ [finish: &__MODULE__.finish/1],
                   env: %{}
                 )
      end)

    assert out =~ "already proven by the finish gate ledger; finish gate skipped"
    refute_received :base_finish
  end

  @tag scenario: "coding-loop/FR-239/S3"
  test "an unproven base runs the finish gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    git!(root, ["commit", "-q", "--allow-empty", "-m", "next"])
    git!(root, ["update-ref", "refs/remotes/origin/green", "HEAD~1"])

    out =
      capture_io(fn ->
        assert {{:ok, _, _}, _} =
                 run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
                   preflight: @pre ++ [finish: &__MODULE__.finish/1],
                   env: %{},
                   base: Git.commit(root, "main")
                 )
      end)

    refute out =~ "finish gate skipped"
    assert_received :base_finish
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
