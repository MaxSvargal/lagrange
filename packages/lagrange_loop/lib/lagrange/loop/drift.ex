defmodule Lagrange.Loop.Drift do
  @moduledoc """
  The watch's check of the work against the operators' strategies
  (`coding-loop/FR-2046`), once per vitals window and with no model call:
  the share of started and runnable changes whose metric line names no
  goal, the goals off target (each goal's `source` read once; a goal that
  cannot be read is `unmeasured`, never off target) and the plan items past
  due. Past a third unlinked, or a goal off target for two windows, it
  opens one orchestrator item `drift:unlinked` or `drift:GOAL`; an item
  still open a window after the orchestrator's last `plan` write goes to
  the person with the goal and the figure. It holds nothing.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.{Claims, Inbox, Orchestrator, Strategy, Watch}
  alias Lagrange.Loop.Store.Event

  @ops %{"<=" => &<=/2, "<" => &</2, ">=" => &>=/2, ">" => &>/2, "==" => &==/2}

  @doc """
  The figures of the window `facts` holds (`:now`, `:minutes`, `:decision`
  and `:seams`: `:claims`, `root -> %{change => holder}`, and `:goal_read`,
  `fn source, goal -> {:ok, number} | {:error, reason} end`).
  """
  @spec figures(Path.t(), map()) :: map()
  def figures(root, facts) do
    seams = facts[:seams] || []
    started = Map.keys((seams[:claims] || (&Claims.read/1)).(root))
    changes = Enum.uniq(started ++ (Watch.startable(facts[:decision] || %{})["changes"] || []))
    goals = for {_op, entry} <- Strategy.newest(root), g <- List.wrap(entry.data["goals"]), do: g
    metrics = MapSet.new(goals, & &1["metric"])
    unlinked = Enum.reject(changes, &MapSet.member?(metrics, metric(root, &1)))
    read = seams[:goal_read] || fn _source, _goal -> {:error, "no reader on this host"} end
    readings = Enum.map(goals, &reading(&1, read))

    %{
      "changes" => length(changes),
      "unlinked" => length(unlinked),
      "unlinked_changes" => Enum.sort(unlinked),
      "share" => share(length(unlinked), length(changes)),
      "goals" => length(goals),
      "off_target" => for(r <- readings, r["outcome"] == "off", do: r),
      "unmeasured" => for(r <- readings, r["outcome"] == "unmeasured", do: r["goal"]),
      "past_due" => past_due(root, facts.now)
    }
  end

  @doc """
  The drift pass of one window: the figures, one `drift` event and the
  items they open or readdress. The figures.
  """
  @spec pass(Path.t(), map()) :: map()
  def pass(root, facts) do
    previous = previous(root)
    figures = figures(root, facts)
    window = facts.now |> DateTime.add(-rem(DateTime.to_unix(facts.now), facts.minutes * 60))

    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "drift",
        data: Map.put(figures, "window", DateTime.to_iso8601(window))
      },
      action: :record
    )

    keep = open_items(root, figures, previous)
    Inbox.close(root, "drift:", keep)
    readdress(root, facts.now, facts.minutes)
    figures
  end

  defp open_items(root, figures, previous) do
    unlinked =
      if figures["goals"] > 0 and figures["unlinked"] * 3 > figures["changes"] do
        open(
          root,
          "drift:unlinked",
          "drift: unlinked share #{figures["share"]} (#{figures["unlinked"]} of #{figures["changes"]} changes), every goal",
          %{"figure" => figures["share"], "goal" => nil}
        )
      end

    off =
      for r <- figures["off_target"], r["goal"] in previous do
        open(
          root,
          "drift:" <> r["goal"],
          "drift: #{r["metric"]} #{r["read"]} against #{r["target"]} for two windows, #{r["goal"]}",
          %{"figure" => r["read"], "goal" => r["goal"]}
        )
      end

    Enum.reject([unlinked | off], &is_nil/1)
  end

  defp open(root, key, reason, data) do
    Inbox.open(root, %{
      kind: "drift",
      addressee: "orchestrator",
      key: key,
      reason: reason,
      data: data
    })

    Inbox.revise(root, key, reason, data)
    key
  end

  defp readdress(root, now, minutes) do
    plan =
      root
      |> Orchestrator.list(kind: "plan")
      |> Enum.map(& &1.inserted_at)
      |> Enum.max(DateTime, fn -> nil end)

    for item <- Inbox.rows(root),
        item.kind == "drift",
        item.addressee != "person",
        plan,
        DateTime.diff(now, plan) >= minutes * 60 do
      goal = item.data["goal"] || "every goal"

      Inbox.revise(
        root,
        item.key,
        "#{item.reason}; still open a window after the plan was rewritten: what should #{goal} give way to at #{item.data["figure"]}?"
      )

      Inbox.escalate(root, item.key)
    end
  end

  defp previous(root) do
    case Event
         |> Ash.Query.filter(repo_root == ^root and kind == "drift")
         |> Ash.Query.sort(inserted_at: :desc)
         |> Ash.Query.limit(1)
         |> Ash.read!() do
      [e] -> for r <- List.wrap(e.data["off_target"]), do: r["goal"]
      [] -> []
    end
  end

  defp reading(goal, read) do
    base = %{"goal" => goal["id"], "metric" => goal["metric"], "target" => goal["target"]}

    with {:ok, value} <- read.(goal["source"], goal),
         [op, limit] <- String.split(to_string(goal["target"]), " ", parts: 2, trim: true),
         {:ok, test} <- Map.fetch(@ops, op),
         {limit, _} <- Float.parse(limit) do
      Map.merge(base, %{
        "read" => value,
        "outcome" => if(test.(value, limit), do: "on", else: "off")
      })
    else
      {:error, reason} ->
        Map.merge(base, %{"outcome" => "unmeasured", "why" => to_string(reason)})

      _ ->
        Map.merge(base, %{"outcome" => "unmeasured", "why" => "target #{goal["target"]} unread"})
    end
  end

  defp metric(root, change) do
    with {:ok, text} <-
           File.read(Path.join([root, "openspec", "changes", change, ".openspec.yaml"])),
         {:ok, meta} <- Metadata.parse(text),
         line when is_binary(line) <- Metadata.text(meta, "metric") do
      line |> String.split(" ") |> hd()
    else
      _ -> nil
    end
  end

  defp share(_n, 0), do: "0"

  defp share(n, total) do
    g = Integer.gcd(n, total)
    if n == 0, do: "0", else: "#{div(n, g)}/#{div(total, g)}"
  end

  defp past_due(root, now) do
    for e <- Orchestrator.list(root, kind: "plan"),
        e.state != "done",
        {:ok, due, _} <- [DateTime.from_iso8601((e.data || %{})["due"] || "")],
        DateTime.compare(due, now) == :lt,
        do: e.key
  end
end
