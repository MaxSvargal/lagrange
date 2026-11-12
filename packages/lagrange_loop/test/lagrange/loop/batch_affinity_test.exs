defmodule Lagrange.Loop.BatchAffinityTest do
  # protects: under batch_rule :affinity a task joins the open batch when it
  # overlaps it or when its best Jaccard index over apps and directory
  # prefixes reaches batch_affinity; :overlap keeps the old join test;
  # config load refuses a rule or threshold it does not know.
  use Lagrange.Loop.Case, async: false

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

  @tag scenario: "coding-loop/FR-347/S2"
  test "the old rule refuses the same pair", %{dir: dir} do
    {{:ok, :converged, loop}, script} = two(dir, @batch, @plan, "[batch_rule: :overlap]")

    [one, two] = sessions(script)
    refute one == two
    [rotated] = events(loop, "rotated")
    assert rotated.data["reason"] =~ "write set does not overlap"
  end

  @tag scenario: "coding-loop/FR-347/S3"
  test "a shared app above the threshold joins, below it rotates", %{dir: dir} do
    # 1.1: app, lib, lib/lagrange, lib/lagrange/loop; 1.2: app, lib, lib/mix,
    # lib/mix/tasks; 2 shared keys of 6.
    a = Batch.keys(%{paths: [@batch], apps: []})
    b = Batch.keys(%{paths: [@task], apps: []})
    assert MapSet.size(MapSet.intersection(a, b)) == 2
    assert MapSet.size(MapSet.union(a, b)) == 6

    {{:ok, :converged, _}, script} =
      two(Path.join(dir, "low"), @batch, @task, "[batch_rule: :affinity, batch_affinity: 0.2]")

    assert [_] = Enum.uniq(sessions(script))

    {{:ok, :converged, loop}, script} =
      two(Path.join(dir, "high"), @batch, @task, "[batch_rule: :affinity, batch_affinity: 0.5]")

    [one, two] = sessions(script)
    refute one == two
    [rotated] = events(loop, "rotated")
    assert rotated.data["reason"] =~ "affinity 0.33"
    assert rotated.data["reason"] =~ "batch_affinity 0.5"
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
  test "no shared app or directory starts a new session", %{dir: dir} do
    {{:ok, :converged, loop}, script} = two(dir, @batch, @run, "[batch_rule: :affinity]")

    [one, two] = sessions(script)
    refute one == two
    [rotated] = events(loop, "rotated")
    assert rotated.data["reason"] =~ "affinity 0.0"
  end

  @tag scenario: "coding-loop/FR-347/S5"
  test "affinity never joins less than overlap" do
    paths =
      for app <- ~w(alpha beta gamma),
          file <- ~w(lib/x/a.ex test/y/b_test.exs),
          do: "packages/#{app}/#{file}"

    apps = ~w(alpha beta gamma)
    sets = for ps <- upto_two(paths), as <- upto_two(apps), do: %{id: "t", paths: ps, apps: as}

    joined =
      for u <- sets, t <- sets do
        batch = Batch.new(u, "opus", :line)
        overlap = Batch.refusal(batch, t, "opus", :line, 6, :overlap, 1.0)
        affinity = Batch.refusal(batch, t, "opus", :line, 6, :affinity, 1.0)
        if is_nil(overlap), do: assert(is_nil(affinity), inspect({u, t, affinity}))
        is_nil(overlap)
      end

    # The universe holds pairs the overlap rule joins and pairs it refuses.
    assert Enum.any?(joined) and not Enum.all?(joined)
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
