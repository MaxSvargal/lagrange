defmodule Lagrange.Loop.ScheduleTest do
  # protects: under batch_rule :affinity the runner takes a change's next
  # task by its affinity to the open batch, never before a task it depends
  # on (a marker, a task number in its text, a shared path or an empty write
  # set), names the tasks it ran ahead of, and the dry-run plan agrees.
  use Lagrange.Loop.Case, async: true

  @batch "packages/lagrange_loop/lib/lagrange/loop/batch.ex"
  @plan "packages/lagrange_loop/lib/lagrange/loop/plan.ex"
  @run "packages/gatehouse/lib/gatehouse/run.ex"

  @s1 ["1.1 Edit `#{@batch}`", "1.2 Edit `#{@run}`", "1.3 Edit `#{@plan}`"]

  defp order(script) do
    for r <- ScriptedAgent.requests(script),
        [_, id] <- [Regex.run(~r/## Task (\S+) of change/, r.prompt)],
        do: {id, r.session}
  end

  defp run(dir, lines, config \\ "[batch_rule: :affinity]", peaks \\ []) do
    root = repo!(dir, %{"c" => %{tasks: tasks(lines)}}, config: config)

    steps =
      for {f, i} <- Enum.with_index(~w(a b c d)),
          do:
            Map.merge(
              %{write: %{"lib/#{f}.ex" => f}},
              if(p = Enum.at(peaks, i), do: %{calls: [p]}, else: %{})
            )

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], Enum.take(steps, length(lines)))
    {loop, order(script)}
  end

  defp ahead(loop) do
    for e <- events(loop, "turn"), a = e.data["ahead_of"], do: {e.data["task"], a}
  end

  @tag scenario: "coding-loop/FR-348/S1"
  test "a later task joins ahead of an unrelated one", %{dir: dir} do
    {loop, order} =
      run(dir, Enum.map(@s1, &(&1 <> " {tokens: 100000}")), "[batch_rule: :affinity]", [
        60_000,
        130_000
      ])

    assert [{"1.1", s1}, {"1.3", s1}, {"1.2", s2}] = order
    refute s1 == s2
    assert ahead(loop) == [{"1.3", ["1.2"]}]
  end

  @tag scenario: "coding-loop/FR-348/S2"
  test "a marked dependency holds the order", %{dir: dir} do
    lines = List.replace_at(@s1, 2, "1.3 Edit `#{@plan}` {after: 1.2}")
    {loop, order} = run(dir, lines)

    assert Enum.map(order, &elem(&1, 0)) == ["1.1", "1.2", "1.3"]
    assert ahead(loop) == []
  end

  @tag scenario: "coding-loop/FR-348/S3"
  test "a shared path is a dependency", %{dir: dir} do
    lines = ["1.1 Edit `#{@batch}`", "1.2 Edit `#{@run}` and `#{@plan}`", "1.3 Edit `#{@plan}`"]
    {_loop, order} = run(dir, lines)

    assert Enum.map(order, &elem(&1, 0)) == ["1.1", "1.2", "1.3"]
  end

  @tag scenario: "coding-loop/FR-348/S4"
  test "an empty write set is a barrier", %{dir: dir} do
    lines = [
      "1.1 Edit `#{@batch}`",
      "1.2 Edit `#{@run}`",
      "1.3 Tidy up",
      "1.4 Edit `#{@plan}`"
    ]

    {_loop, order} = run(dir, lines)

    assert Enum.map(order, &elem(&1, 0)) == ["1.1", "1.2", "1.3", "1.4"]
  end

  @tag scenario: "coding-loop/FR-348/S6"
  test "a task that names an earlier one runs after it", %{dir: dir} do
    lines = List.replace_at(@s1, 2, "1.3 Edit `#{@plan}`: extend the function task 1.2 adds")
    {loop, order} = run(dir, lines)

    assert Enum.map(order, &elem(&1, 0)) == ["1.1", "1.2", "1.3"]
    assert ahead(loop) == []
  end

  @tag scenario: "coding-loop/FR-348/S5"
  test "the dry-run plan shows the runner's order", %{dir: dir} do
    affinity = repo!(Path.join(dir, "affinity"), %{"c" => %{tasks: tasks(@s1)}})

    assert Lagrange.Loop.Plan.text(affinity, ["c"], base: "main") =~
             ~r/session 1 on \S+: c 1\.1, c 1\.3\nsession 2 on \S+: c 1\.2\n/

    overlap =
      repo!(Path.join(dir, "overlap"), %{"c" => %{tasks: tasks(@s1)}},
        config: "[batch_rule: :overlap]"
      )

    assert Lagrange.Loop.Plan.text(overlap, ["c"], base: "main") =~
             ~r/session 1 on \S+: c 1\.1, c 1\.2\nsession 2 on \S+: c 1\.3\n/
  end
end
