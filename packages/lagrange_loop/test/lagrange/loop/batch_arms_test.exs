defmodule Lagrange.Loop.BatchArmsTest do
  # protects: with batch_rotate the runner alternates one-task and configured
  # coder sessions, records the arm, and status compares the arms.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Status

  defp closed(arm, tokens, i),
    do: %{
      kind: "closed",
      change: "c",
      loop_id: "l",
      data: %{
        "task" => "1.#{i}",
        "arm" => arm,
        "tokens" => tokens,
        "cost_usd" => tokens / 100_000,
        "first_pass" => true,
        "repairs" => 0,
        "session" => "s#{arm}#{i}"
      }
    }

  defp arm_events(one, config) do
    for(i <- 1..one, do: closed("one", 50_000, i)) ++
      for i <- 1..config, do: closed("config", 30_000, i)
  end

  @tag scenario: "coding-loop/FR-254/S1"
  test "the arms alternate", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two", "1.3 Three", "1.4 Four"])}},
        config: "[batch_tasks: 6, batch_rotate: true]"
      )

    steps = for f <- ~w(a b c d), do: %{write: %{"lib/#{f}.ex" => f}}
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    [s1, s2, s3, s4] = Enum.map(ScriptedAgent.requests(script), & &1.session)
    assert s2 == s3 and s3 == s4
    refute s1 == s2

    assert Enum.map(events(loop, "closed"), & &1.data["arm"]) ==
             ["one", "config", "config", "config"]

    assert events(loop, "turn") |> Enum.map(& &1.data["arm"]) |> Enum.uniq() ==
             ["one", "config"]
  end

  @tag scenario: "coding-loop/FR-254/S2"
  test "without the flag no event carries an arm", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two", "1.3 Three"])}},
        config: "[batch_tasks: 6]"
      )

    steps = for f <- ~w(a b c), do: %{write: %{"lib/#{f}.ex" => f}}
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    assert [_] = script |> ScriptedAgent.requests() |> Enum.map(& &1.session) |> Enum.uniq()
    assert Enum.all?(events(loop, "closed") ++ events(loop, "turn"), &is_nil(&1.data["arm"]))
    refute Status.format([], [], Status.metrics(events(loop))) =~ "Batch arms"
  end

  @tag scenario: "coding-loop/FR-254/S3"
  test "figures per arm" do
    text = Status.format([], [], Status.metrics(arm_events(12, 4)))

    assert text =~
             "  one: 12 closed, 50000 tokens and $0.5 per closed task, first-pass 100%, repair rounds 0.00"

    assert text =~
             "  config: 4 closed, 30000 tokens and $0.3 per closed task, first-pass 100%, repair rounds 0.00"
  end

  @tag scenario: "coding-loop/FR-254/S4"
  test "a small arm is not yet meaningful" do
    text = Status.format([], [], Status.metrics(arm_events(12, 4)))

    assert text =~ "arm config has 4 closed tasks"
    assert text =~ "the comparison is not yet meaningful"
    refute text =~ "arm one has"
    refute Status.format([], [], Status.metrics(arm_events(12, 10))) =~ "not yet meaningful"
  end
end
