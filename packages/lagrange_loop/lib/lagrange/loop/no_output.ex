defmodule Lagrange.Loop.NoOutput do
  @moduledoc """
  The output alarm of a repository (`coding-loop/FR-578`): while a loop
  that started before the last `health: [output_minutes:]` minutes still
  runs and no task commit landed in them, one `no_output` item for the
  orchestrator, keyed by the repository, names the running loops and the
  window's task starts and coder turns with edits.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Loop}

  @shown 12

  @doc """
  The task commits, the coder turns with edits and the task starts of the
  loops of `root` since `from`.
  """
  @spec figures(Path.t(), DateTime.t()) :: %{
          commits: non_neg_integer(),
          edited: non_neg_integer(),
          starts: non_neg_integer(),
          last_commit: DateTime.t() | nil
        }
  def figures(root, from) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["closed", "turn", "task_started"] and inserted_at >= ^from)
      |> Ash.read!()

    commits = Enum.filter(events, &(&1.kind == "closed" and &1.data["commit"] not in [nil, ""]))

    %{
      commits: length(commits),
      edited: Enum.count(events, &(&1.kind == "turn" and (&1.data["edited"] || 0) > 0)),
      starts: Enum.count(events, &(&1.kind == "task_started")),
      last_commit: commits |> Enum.map(& &1.inserted_at) |> Enum.max(DateTime, fn -> nil end)
    }
  end

  @doc """
  Opens, keeps or closes the `no_output` item of `root` at `now` under
  `config`'s `health: [output_minutes:]`; `:silent` while the item is open,
  `:moving` otherwise.
  """
  @spec check(Path.t(), keyword(), DateTime.t()) :: :silent | :moving
  def check(root, config, now) do
    key = "no_output:" <> Path.basename(root)
    minutes = config[:health][:output_minutes]
    from = minutes && DateTime.add(now, -minutes * 60)
    old = if from, do: running_since(root, from), else: []
    figures = if old != [], do: figures(root, from), else: %{commits: 1}

    if old != [] and figures.commits == 0 do
      alert(root, config, key, {old, figures, minutes}, now)
      :silent
    else
      Inbox.close(root, key)
      :moving
    end
  end

  defp running_since(root, from) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(is_nil(outcome) and inserted_at < ^from)
    |> Ash.read!()
  end

  defp alert(root, config, key, {loops, figures, minutes}, now) do
    last = last_events(root, Enum.map(loops, & &1.id))

    named =
      loops
      |> Enum.take(@shown)
      |> Enum.map(fn loop ->
        line = "loop #{String.slice(loop.id, 0, 8)} (#{Enum.join(loop.changes, ", ")})"

        case last[loop.id] do
          nil -> line <> ": no event"
          e -> line <> ": last event #{e.kind} #{age(e.inserted_at, now)} ago"
        end
      end)

    rest = if length(loops) > @shown, do: ["and #{length(loops) - @shown} more"], else: []

    reason =
      "#{length(loops)} loops ran through the last #{minutes} min with no task commit; " <>
        "#{figures.starts} task starts and #{figures.edited} coder turns with edits:\n" <>
        Enum.join(named ++ rest, "\n")

    attrs = %{
      kind: "no_output",
      addressee: "orchestrator",
      key: key,
      reason: reason,
      evidence: "mix lagrange.loop status",
      data: %{"starts" => figures.starts, "edited" => figures.edited, "minutes" => minutes}
    }

    if Inbox.alert(root, config, attrs) == :new,
      do:
        IO.puts(
          :stderr,
          "warning: #{Path.basename(root)}: #{length(loops)} loops ran #{minutes} min with no task commit"
        )
  end

  defp last_events(_root, []), do: %{}

  defp last_events(root, ids) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(loop_id in ^ids)
    |> Ash.read!()
    |> Enum.group_by(& &1.loop_id)
    |> Map.new(fn {id, es} -> {id, Enum.max_by(es, & &1.inserted_at, DateTime)} end)
  end

  defp age(at, now) do
    s = max(DateTime.diff(now, at), 0)

    cond do
      s >= 86_400 -> "#{div(s, 86_400)} d"
      s >= 3600 -> "#{div(s, 3600)} h"
      true -> "#{div(s, 60)} min"
    end
  end
end
