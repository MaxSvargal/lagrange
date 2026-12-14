defmodule Lagrange.Loop.BatchPropertyTest do
  # protects: coding-loop/FR-051, coding-loop/FR-052, coding-loop/FR-349 over
  # seeded random queues: a session of several tasks never passes its
  # budget, a session ends only when the budget, the cap or the model
  # refuses the next task, each change's dependency order holds, and no
  # two lines the watch starts claim colliding paths.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Batch, Schedule, Watch}

  @runs 300
  @dirs ~w(lib/shop/orders lib/shop/stock lib/billing test/shop/orders test/billing priv/data)

  defp random(seed, fun) do
    :rand.seed(:exsss, {seed, seed * 7 + 1, seed * 13 + 2})
    fun.()
  end

  defp path, do: "#{Enum.random(@dirs)}/f#{:rand.uniform(6)}.ex"

  defp change(name) do
    for i <- 1..:rand.uniform(7) do
      group = div(i - 1, 3) + 1

      %{
        id: "#{group}.#{i}",
        change: name,
        text: if(:rand.uniform(5) == 1 and i > 1, do: "after #{group}.#{i - 1}", else: "edit"),
        markers: %{},
        estimate: if(:rand.uniform(3) == 1, do: nil, else: 10_000 * :rand.uniform(12)),
        paths: for(_ <- 1..:rand.uniform(3), do: path()) |> Enum.uniq(),
        apps: []
      }
    end
  end

  defp queue, do: Enum.flat_map(1..:rand.uniform(4), &change("c#{&1}"))

  defp plan(tasks, opts) do
    Batch.plan(
      tasks,
      Keyword.merge(
        [
          model_of: fn t -> if t.change == "c4", do: "sonnet", else: "opus" end,
          rule: :affinity,
          budget: 220_000,
          prefix: 40_000
        ],
        opts
      )
    )
  end

  test "a session of several tasks stays within its budget and ends only on a refusal" do
    for seed <- 1..@runs do
      random(seed, fn ->
        tasks = queue()
        cap = Enum.random([nil, nil, 2, 5])
        sessions = plan(tasks, cap: cap)
        est = &Batch.estimate(&1, [], [])

        assert Enum.sort(Enum.flat_map(sessions, & &1.tasks)) == Enum.sort(tasks)

        for s <- sessions do
          assert s.peak == 40_000 + Enum.sum(Enum.map(s.tasks, est))
          assert s.peak <= 220_000 or length(s.tasks) == 1, inspect({seed, s.peak})
          assert is_nil(cap) or length(s.tasks) <= cap
        end

        for [s, t] <- Enum.chunk_every(sessions, 2, 1, :discard) do
          [next | _] = t.tasks

          assert s.peak + est.(next) > 220_000 or length(s.tasks) == cap or s.model != t.model,
                 inspect({seed, s.peak, next.id})
        end
      end)
    end
  end

  test "every task runs after the earlier tasks of its change it depends on" do
    for seed <- 1..@runs do
      random(seed, fn ->
        tasks = queue()
        order = tasks |> plan([]) |> Enum.flat_map(& &1.tasks)
        at = order |> Enum.with_index() |> Map.new()

        for {later, i} <- Enum.with_index(tasks),
            earlier <- Enum.take(tasks, i),
            earlier.change == later.change,
            Schedule.depends?(later, earlier) do
          assert at[earlier] < at[later], inspect({seed, earlier.id, later.id})
        end
      end)
    end
  end

  test "a batch crosses into the line's next change while the budget admits it" do
    a = [%{id: "1.1", change: "a", text: "x", paths: ["lib/a.ex"], apps: [], estimate: 30_000}]
    b = [%{id: "1.1", change: "b", text: "x", paths: ["lib/z/b.ex"], apps: [], estimate: 30_000}]

    assert [%{tasks: [%{change: "a"}, %{change: "b"}], peak: 100_000}] = plan(a ++ b, [])
  end

  defp row(id, paths) do
    %{
      id: id,
      status: "approved",
      planned: true,
      plan_ready: false,
      open: [],
      dangling: [],
      priority: nil,
      locks: [],
      claim: Enum.map(paths, &("path:" <> &1)),
      apps: paths |> Enum.flat_map(&String.split(Path.dirname(&1), "/")) |> Enum.uniq(),
      tasks: length(paths),
      specs: true
    }
  end

  @ctx %{
    paused: nil,
    limit: nil,
    live: [],
    plan_approval: :auto,
    line_tasks: 12,
    line_affinity: 0.5,
    followups: MapSet.new(),
    followups_max: 10,
    ran: MapSet.new(),
    planning: MapSet.new()
  }

  test "no two lines the watch starts claim colliding paths" do
    for seed <- 1..@runs do
      random(seed, fn ->
        rows = for i <- 1..(2 + :rand.uniform(6)), do: row("c#{i}", Enum.uniq([path(), path()]))
        claims = Map.new(rows, &{&1.id, &1.claim})
        lines = Watch.decide(rows, @ctx).start

        for {x, i} <- Enum.with_index(lines), y <- Enum.drop(lines, i + 1) do
          ours = Enum.flat_map(x, &claims[&1])
          theirs = Enum.flat_map(y, &claims[&1])
          assert MapSet.disjoint?(MapSet.new(ours), MapSet.new(theirs)), inspect({seed, x, y})
        end
      end)
    end
  end
end
