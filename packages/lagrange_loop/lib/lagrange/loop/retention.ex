defmodule Lagrange.Loop.Retention do
  @moduledoc """
  Keeps the loop store bounded (`coding-loop/FR-10236`): events older than 14 days
  that no open run owns and no failed change is judged by, items closed over 7 days ago (a digest stays, it
  keeps its commit single), and holds lifted over 14 days ago, each removed
  in one query. The metrics read 14 days at most (`Lagrange.Loop.Opening`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Hold, Item}

  @event_days 14
  @item_days 7
  @hold_days 14

  # What `Lagrange.Loop.Failures` and the watch judge a failed loop by. It outlives the
  # window until a later loop of the change converged: without it an old failure, or an
  # orphan, reads as one with no cause (`coding-loop/FR-12496`).
  @causes ~w(crashed skipped verdict harness_fault worktree_failed prepared unit_ended unit_stopped
             reaped orphaned slot_timeout delivery_failed duplicate handed_back loop_ended)

  @doc "Once per UTC day of `now` in `root`: removes what the windows no longer keep. `:pruned` or `:done`."
  @spec prune(Path.t(), DateTime.t()) :: :pruned | :done
  def prune(root, now) do
    stamp = now |> DateTime.to_date() |> Date.to_iso8601()

    if Event
       |> Ash.Query.for_read(:in_repo, %{repo_root: root})
       |> Ash.Query.filter(kind == "retention" and data[:day] == ^stamp)
       |> Ash.exists?() do
      :done
    else
      Ash.create!(Event, %{repo_root: root, kind: "retention", data: %{"day" => stamp}},
        action: :record
      )

      sweep(now)
      :pruned
    end
  end

  @doc "Removes every event, item and hold outside its window as of `now`."
  @spec sweep(DateTime.t()) :: :ok
  def sweep(now) do
    Event
    |> Ash.Query.filter(
      inserted_at < ^ago(now, @event_days) and
        fragment(
          "? IS NULL OR ? NOT IN (SELECT id FROM task_runs WHERE state IN ('waiting', 'running', 'stalled'))",
          task_run_id,
          task_run_id
        ) and
        not (kind in @causes and
               fragment(
                 """
                 COALESCE(? IN (SELECT l.id FROM loops l CROSS JOIN LATERAL unnest(l.changes) c
                 LEFT JOIN (SELECT o.repo_root, d, max(o.inserted_at) AS at
                 FROM loops o CROSS JOIN LATERAL unnest(o.changes) d
                 WHERE o.outcome = 'converged' GROUP BY 1, 2) done
                 ON done.repo_root = l.repo_root AND done.d = c
                 WHERE l.outcome = 'failed' AND (done.at IS NULL OR done.at < l.inserted_at)), false)
                 """,
                 loop_id
               ))
    )
    |> destroy()

    Item
    |> Ash.Query.filter(closed_at < ^ago(now, @item_days) and kind != "digest")
    |> destroy()

    Hold |> Ash.Query.filter(lifted_at < ^ago(now, @hold_days)) |> destroy()
  end

  defp destroy(query),
    do:
      query
      |> Ash.bulk_destroy!(:destroy, %{}, strategy: :atomic, return_errors?: true)
      |> then(fn _ -> :ok end)

  defp ago(now, days), do: DateTime.add(now, -days * 86_400)
end
