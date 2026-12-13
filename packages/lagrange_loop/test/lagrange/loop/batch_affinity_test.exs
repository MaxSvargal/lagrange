defmodule Lagrange.Loop.BatchAffinityTest do
  # protects: every write set joins the open batch while the budget admits
  # it; under batch_rule :affinity the overlapping task, then the highest
  # Jaccard index over apps and directory prefixes, runs next; :overlap keeps
  # tasks.md order; config load refuses a rule or threshold it does not know.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Batch

  @batch "packages/lagrange_loop/lib/lagrange/loop/batch.ex"
  @plan "packages/lagrange_loop/lib/lagrange/loop/plan.ex"
  @task "packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex"
  @run "packages/gatehouse/lib/gatehouse/run.ex"

  defp sessions(script), do: Enum.map(ScriptedAgent.requests(script), & &1.session)

  defp two(dir, one, two, config) do
    body = tasks(["1.1 Edit `#{one}`", "1.2 Edit `#{two}`"])
    root = repo!(dir, %{"c" => %{tasks: body}}, config: config)
    steps = [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}]
    run_loop(root, ["c"], steps)
  end

  @tag scenario: "coding-loop/FR-347/S1"
  test "one directory, no shared path and no app share a session", %{dir: dir} do
    {{:ok, :converged, loop}, script} = two(dir, @batch, @plan, "[batch_rule: :affinity]")

    assert [_] = Enum.uniq(sessions(script))
    assert length(sessions(script)) == 2
    assert events(loop, "rotated") == []
  end

  defp order(paths, rule) do
    tasks =
      for {path, i} <- Enum.with_index(paths, 1),
          do: %{id: "1.#{i}", change: "c", text: "Edit", paths: [path], apps: []}

    tasks
    |> Batch.plan(model_of: fn _ -> "opus" end, rule: rule, budget: 220_000)
    |> Enum.map(fn s -> Enum.map(s.tasks, & &1.id) end)
  end

  @tag scenario: "coding-loop/FR-347/S2"
  test "the old rule keeps the same pair in tasks.md order in one session" do
    batch = Batch.new(%{id: "1.1", paths: [@batch], apps: []}, "o", :l)
    assert {false, _} = Batch.rank(batch, %{paths: [@plan], apps: []})
    assert Batch.refusal(batch, %{paths: [@plan], apps: []}, "o", :l, nil) == nil
    assert order([@batch, @run, @plan], :overlap) == [["1.1", "1.2"], ["1.3"]]
    assert order([@batch, @plan], :overlap) == [["1.1", "1.2"]]
  end

  @tag scenario: "coding-loop/FR-347/S3"
  test "a shared app orders the nearer task first whatever the threshold" do
    # 1.1: app, lib, lib/lagrange, lib/lagrange/loop; 1.2: app, lib, lib/mix,
    # lib/mix/tasks; 2 shared keys of 6.
    a = Batch.keys(%{paths: [@batch], apps: []})
    b = Batch.keys(%{paths: [@task], apps: []})
    assert MapSet.size(MapSet.intersection(a, b)) == 2
    assert MapSet.size(MapSet.union(a, b)) == 6

    assert Batch.rank(Batch.new(%{id: "1.1", paths: [@batch], apps: []}, "o", :l), %{
             paths: [@task],
             apps: []
           }) ==
             {false, 2 / 6}

    assert order([@batch, @run, @task], :affinity) == [["1.1", "1.3"], ["1.2"]]
  end

  # The rotation the loop store shows most (MEASURED 2026-11-13, 38 of 41
  # rotations): two tasks of one change in one app naming different files.
  test "two tasks in one app naming different files share a session", %{dir: dir} do
    cli = "packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex"
    # 1.1: app, lib, lib/lagrange, lib/lagrange/loop; 1.2 adds loop/agent: 4 of 5.
    assert Batch.jaccard(
             Batch.keys(%{paths: [@batch], apps: []}),
             Batch.keys(%{paths: [cli], apps: []})
           ) ==
             0.8

    {{:ok, :converged, loop}, script} = two(dir, @batch, cli, "[]")

    assert [_] = Enum.uniq(sessions(script))
    assert events(loop, "rotated") == []
  end

  @tag scenario: "coding-loop/FR-347/S4"
  test "a task with no shared app or directory runs after the nearer ones" do
    assert Batch.affinity(Batch.new(%{id: "1.1", paths: [@batch], apps: []}, "o", :l), %{
             paths: [@run],
             apps: []
           }) ==
             0.0

    assert order([@batch, @run, @plan], :affinity) == [["1.1", "1.3"], ["1.2"]]
  end

  @tag scenario: "coding-loop/FR-347/S5"
  test "every write set joins, and an overlapping one ranks above every other" do
    paths =
      for app <- ~w(alpha beta gamma),
          file <- ~w(lib/x/a.ex test/y/b_test.exs),
          do: "packages/#{app}/#{file}"

    apps = ~w(alpha beta gamma)
    sets = for ps <- upto_two(paths), as <- upto_two(apps), do: %{id: "t", paths: ps, apps: as}

    for u <- sets do
      batch = Batch.new(u, "opus", :line)
      ranks = for t <- sets, do: Batch.rank(batch, t)
      assert Enum.all?(sets, &is_nil(Batch.refusal(batch, &1, "opus", :line, nil)))
      {near, far} = Enum.split_with(ranks, &elem(&1, 0))
      if far != [], do: assert(Enum.min(near, fn -> {true, 1.0} end) > Enum.max(far))
    end
  end

  defp upto_two(list) do
    [[]] ++ Enum.map(list, &[&1]) ++ for(a <- list, b <- list, a < b, do: [a, b])
  end

  @tag scenario: "coding-loop/FR-347/S6"
  test "config load refuses an unknown rule and a threshold out of range", %{dir: dir} do
    for {name, config, pattern} <- [
          {"rule", "[batch_rule: :nearest]", ~r/^loop: \[batch_rule: :nearest\] /},
          {"threshold", "[batch_affinity: 0]", ~r/^loop: \[batch_affinity: 0\] /}
        ] do
      root = repo!(Path.join(dir, name), %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
      {{:refused, reasons}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

      assert Enum.any?(reasons, &(&1 =~ pattern)), inspect(reasons)
      assert ScriptedAgent.requests(script) == []
    end
  end
end
