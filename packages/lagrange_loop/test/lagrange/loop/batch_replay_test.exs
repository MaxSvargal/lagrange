defmodule Lagrange.Loop.BatchReplayTest do
  # protects: coding-loop/FR-051, coding-loop/FR-052, coding-loop/FR-349 over
  # a product's queue (173 approved changes, 4276 open tasks, names and path
  # segments replaced, no contract app): batching by budget, with lines
  # formed by write-set keys, takes more tasks per session and more of the
  # budget than the cap-and-join rule, and no session passes the budget
  # unless its one task's estimate does.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Batch, Schedule}

  @fixture Path.expand("../../fixtures/loop/queue_replay.tsv", __DIR__)
  @budget 220_000
  @prefix 40_000
  @line_tasks 12
  @line_affinity 0.5

  # MEASURED 2026-12-13: the queue's loop sessions peaked at 121000 with one
  # task each over a 40000 prefix; lanes on the same product closed 40 tasks
  # in 7 contexts of about 300000 tokens.
  @loop_task 81_000
  @lane_task 45_000

  defp queue do
    @fixture
    |> File.stream!()
    |> Stream.reject(&String.starts_with?(&1, "#"))
    |> Enum.map(fn line ->
      [change, id, tokens, paths, apps, after_, refs] =
        line |> String.trim_trailing("\n") |> String.split("\t")

      %{
        change: change,
        id: id,
        estimate: if(tokens == "", do: nil, else: String.to_integer(tokens)),
        paths: String.split(paths, ",", trim: true),
        apps: String.split(apps, ",", trim: true),
        markers: if(after_ == "", do: %{}, else: %{"after" => after_}),
        text: refs
      }
    end)
    |> Enum.chunk_by(& &1.change)
  end

  defp keys(tasks),
    do: tasks |> Enum.map(&Batch.keys/1) |> Enum.reduce(MapSet.new(), &MapSet.union/2)

  # The lines of coding-loop/FR-349: a change whose tasks name no app joins
  # the first change by the Jaccard index of their write-set keys.
  defp lines(changes) do
    {lines, _} =
      Enum.reduce(changes, {[], MapSet.new()}, fn [t | _] = c, {lines, taken} ->
        cond do
          MapSet.member?(taken, t.change) ->
            {lines, taken}

          MapSet.size(keys(c)) == 0 ->
            {lines ++ [c], MapSet.put(taken, t.change)}

          true ->
            members =
              Enum.reduce(changes, [c], fn [u | _] = d, acc ->
                if u.change != t.change and not MapSet.member?(taken, u.change) and
                     Batch.jaccard(keys(d), keys(c)) >= @line_affinity and
                     length(List.flatten(acc)) + length(d) <= @line_tasks,
                   do: acc ++ [d],
                   else: acc
              end)

            {lines ++ [List.flatten(members)],
             Enum.reduce(members, taken, &MapSet.put(&2, hd(&1).change))}
        end
      end)

    lines
  end

  defp size(task, cost), do: task.estimate || cost

  # The rule before the change: one line per change, batch_tasks: 6, and a
  # task joins only when it overlaps the batch or reaches batch_affinity 0.2;
  # the next task's estimate is its {tokens:} or the session's mean size.
  defp before(changes, cost) do
    Enum.flat_map(changes, &old_sessions(&1, nil, [], cost))
  end

  defp old_sessions([], open, acc, _cost), do: Enum.reverse(List.wrap(open) ++ acc)

  defp old_sessions(tasks, open, acc, cost) do
    batch = open && open.batch
    fits? = &(open != nil and length(batch.tasks) < 6 and old_join?(batch, &1))
    {task, rest, _} = Schedule.next(tasks, batch, :affinity, fits?)
    est = open && (task.estimate || div(open.peak - @prefix, length(open.batch.tasks)))

    if fits?.(task) && open.peak + est <= @budget do
      old_sessions(
        rest,
        %{open | batch: Batch.add(batch, task), peak: open.peak + size(task, cost)},
        acc,
        cost
      )
    else
      fresh = %{batch: Batch.new(task, "opus", :line), peak: @prefix + size(task, cost)}
      old_sessions(rest, fresh, List.wrap(open) ++ acc, cost)
    end
  end

  defp old_join?(batch, task) do
    {overlap, affinity} = Batch.rank(batch, task)
    overlap or affinity >= 0.2
  end

  defp after_(changes, cost) do
    changes
    |> lines()
    |> Enum.flat_map(
      &Batch.plan(&1,
        model_of: fn _ -> "opus" end,
        rule: :affinity,
        budget: @budget,
        prefix: @prefix,
        estimate: fn t -> size(t, cost) end
      )
    )
    |> Enum.map(&%{batch: %{tasks: &1.tasks}, peak: &1.peak})
  end

  defp figures(sessions) do
    tasks = Enum.sum(Enum.map(sessions, &length(&1.batch.tasks)))
    peak = Enum.sum(Enum.map(sessions, & &1.peak)) / length(sessions)

    %{
      sessions: length(sessions),
      per_session: tasks / length(sessions),
      peak: round(peak),
      share: peak / @budget
    }
  end

  test "batching by budget takes more tasks and more of the budget per session" do
    changes = queue()
    assert length(changes) == 173
    assert changes |> List.flatten() |> length() == 4276

    report =
      for {name, cost} <- [loop: @loop_task, lane: @lane_task] do
        old = figures(before(changes, cost))
        new = after_(changes, cost)
        now = figures(new)

        assert now.per_session > old.per_session, inspect({name, old, now})
        assert now.share > old.share, inspect({name, old, now})
        assert Enum.all?(new, &(&1.peak <= @budget or length(&1.batch.tasks) == 1))
        {name, old, now}
      end

    [{:loop, _, loop}, {:lane, _, lane}] = report
    assert loop.per_session >= 1.9 and loop.share >= 0.8, inspect(loop)
    assert lane.per_session >= 3.5 and lane.share >= 0.8, inspect(lane)
  end
end
