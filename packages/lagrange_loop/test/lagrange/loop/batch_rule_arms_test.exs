defmodule Lagrange.Loop.BatchRuleArmsTest do
  # protects: with batch_rotate: :rule the runner alternates overlap and
  # affinity coder sessions, each joining and picking tasks under its own
  # rule and recording its arm; batch_rule: :overlap alone restores the old
  # order with no arm.
  use Lagrange.Loop.Case, async: false

  @batch "packages/lagrange_loop/lib/lagrange/loop/batch.ex"
  @plan "packages/lagrange_loop/lib/lagrange/loop/plan.ex"
  @run "packages/gatehouse/lib/gatehouse/run.ex"

  @s1 ["1.1 Edit `#{@batch}`", "1.2 Edit `#{@run}`", "1.3 Edit `#{@plan}`"]

  defp run(dir, config) do
    root = repo!(dir, %{"c" => %{tasks: tasks(@s1)}}, config: config)
    steps = for f <- ~w(a b c), do: %{write: %{"lib/#{f}.ex" => f}}
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)
    {loop, script}
  end

  # The task ids each session ran, in order, from the scripted agent's
  # requests.
  defp sessions(script) do
    script
    |> ScriptedAgent.requests()
    |> Enum.map(fn r ->
      {r.session, hd(Regex.run(~r/## Task (\S+) of change/, r.prompt, capture: :all_but_first))}
    end)
    |> Enum.chunk_by(&elem(&1, 0))
    |> Enum.map(fn chunk -> Enum.map(chunk, &elem(&1, 1)) end)
  end

  @tag scenario: "coding-loop/FR-350/S1"
  test "the rule arms alternate", %{dir: dir} do
    {loop, script} = run(dir, "[batch_rotate: :rule, batch_tasks: 6]")

    assert sessions(script) == [["1.1"], ["1.2"], ["1.3"]]

    assert Enum.map(events(loop, "closed"), &{&1.data["task"], &1.data["arm"]}) ==
             [{"1.1", "overlap"}, {"1.2", "affinity"}, {"1.3", "overlap"}]

    assert Enum.map(events(loop, "turn"), &{&1.data["task"], &1.data["arm"]}) ==
             [{"1.1", "overlap"}, {"1.2", "affinity"}, {"1.3", "overlap"}]
  end

  @tag scenario: "coding-loop/FR-350/S5"
  test "the old rule restored", %{dir: dir} do
    {loop, script} = run(dir, "[batch_rule: :overlap]")

    assert sessions(script) == [["1.1"], ["1.2"], ["1.3"]]
    assert Enum.all?(events(loop, "closed") ++ events(loop, "turn"), &is_nil(&1.data["arm"]))
  end
end
