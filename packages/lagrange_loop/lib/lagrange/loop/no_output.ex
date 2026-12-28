defmodule Lagrange.Loop.NoOutput do
  @moduledoc """
  The output alarm of a repository (`coding-loop/FR-578`): while a loop
  that started before the last `health: [output_minutes:]` minutes still
  runs and no task commit landed in them, one `no_output` item for the
  orchestrator, keyed by the repository, names the running loops and the
  window's task starts and coder turns with edits; a later tick refreshes
  them on the open item. A loop whose gate waits for a check seat is named as
  waiting and opens no item (`coding-loop/FR-12303`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{GateWait, Inbox}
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
      edited: Enum.count(events, &(&1.kind == "turn" and &1.data["edited"] == true)),
      starts: Enum.count(events, &(&1.kind == "task_started")),
      last_commit: commits |> Enum.map(& &1.inserted_at) |> Enum.max(DateTime, fn -> nil end)
    }
  end

  @doc """
  The output figures of `root` at `now` over a window of `minutes`
  (`coding-loop/FR-579`): task commits in the last hour, task commits per
  hour over the window, coder turns with edits and task starts in it, and
  the minutes since the last task commit, `nil` for none.
  """
  @spec summary(Path.t(), pos_integer(), DateTime.t()) :: map()
  def summary(root, minutes, now) do
    window = figures(root, DateTime.add(now, -minutes * 60))
    hour = figures(root, DateTime.add(now, -3600))

    last =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "closed" and fragment("coalesce(?->>'commit', '') <> ''", data))
      |> Ash.read!()
      |> Enum.map(& &1.inserted_at)
      |> Enum.max(DateTime, fn -> nil end)

    %{
      "last_hour" => hour.commits,
      "per_hour" => Float.round(window.commits * 60 / minutes, 1),
      "minutes" => minutes,
      "edited" => window.edited,
      "starts" => window.starts,
      "last_commit_minutes" => last && div(max(DateTime.diff(now, last), 0), 60)
    }
  end

  @doc "The `output:` line of `summary/3`."
  @spec line(map()) :: String.t()
  def line(s) do
    last =
      case s["last_commit_minutes"] do
        nil -> "none"
        m -> "#{age(m * 60)} ago"
      end

    "output: #{s["last_hour"]} task commits in 1 h, #{s["per_hour"]}/h over #{s["minutes"]} min; " <>
      "#{s["edited"]} edited turns, #{s["starts"]} task starts; last task commit #{last}"
  end

  @doc """
  Opens, refreshes or closes the `no_output` item of `root` at `now` under
  `config`'s `health: [output_minutes:]`; `:silent` while the item is open,
  `:moving` otherwise.
  """
  @spec check(Path.t(), keyword(), DateTime.t()) :: :silent | :moving
  def check(root, config, now) do
    key = "no_output:" <> Path.basename(root)
    minutes = config[:health][:output_minutes]
    from = minutes && DateTime.add(now, -minutes * 60)
    waits = GateWait.open(now)

    {waiting, old} =
      Enum.split_with(if(from, do: running_since(root, from), else: []), &waits[&1.id])

    figures = if old != [], do: figures(root, from), else: %{commits: 1}

    if old != [] and figures.commits == 0 do
      waiting = for loop <- waiting, do: "#{named(loop)} #{GateWait.said(waits[loop.id], now)}"
      alert(root, config, key, {old, figures, minutes, waiting}, now)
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

  defp alert(root, config, key, {loops, figures, minutes, waiting}, now) do
    last = last_events(root, Enum.map(loops, & &1.id))

    named =
      loops
      |> Enum.take(@shown)
      |> Enum.map(fn loop ->
        case last[loop.id] do
          nil -> named(loop) <> ": no event"
          e -> named(loop) <> ": last event #{e.kind} #{age(e.inserted_at, now)} ago"
        end
      end)

    rest = if length(loops) > @shown, do: ["and #{length(loops) - @shown} more"], else: []

    reason =
      "#{length(loops)} loops ran through the last #{minutes} min with no task commit; " <>
        "#{figures.starts} task starts and #{figures.edited} coder turns with edits:\n" <>
        Enum.join(named ++ rest ++ waiting, "\n")

    attrs = %{
      kind: "no_output",
      addressee: "orchestrator",
      key: key,
      reason: reason,
      evidence: "mix lagrange.loop status",
      data: %{"starts" => figures.starts, "edited" => figures.edited, "minutes" => minutes}
    }

    case Inbox.alert(root, config, attrs) do
      :new ->
        IO.puts(
          :stderr,
          "warning: #{Path.basename(root)}: #{length(loops)} loops ran #{minutes} min with no task commit"
        )

      :open ->
        Inbox.revise(root, key, reason, attrs.data)
    end
  end

  defp named(loop), do: "loop #{String.slice(loop.id, 0, 8)} (#{Enum.join(loop.changes, ", ")})"

  defp last_events(_root, []), do: %{}

  defp last_events(root, ids) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(loop_id in ^ids)
    |> Ash.read!()
    |> Enum.group_by(& &1.loop_id)
    |> Map.new(fn {id, es} -> {id, Enum.max_by(es, & &1.inserted_at, DateTime)} end)
  end

  defp age(at, now), do: age(max(DateTime.diff(now, at), 0))

  defp age(s) do
    cond do
      s >= 86_400 -> "#{div(s, 86_400)} d"
      s >= 3600 -> "#{div(s, 3600)} h"
      true -> "#{div(s, 60)} min"
    end
  end
end
