defmodule Lagrange.Loop.PlanItems do
  @moduledoc """
  Plan items, the orchestrator's promises with a time (`coding-loop/FR-876`
  to `coding-loop/FR-879`): the `plan` ledger entries `add/3` writes with a
  due time and a target, their states, and the watch's due pass, which
  raises an item not started at its due time and sends it to the person
  when it stays late.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.{Claims, Git, Inbox, Orchestrator, Watch}
  alias Lagrange.Loop.Store.Event

  @lane ~r/^[a-z0-9][a-z0-9-]*$/
  @escalate_minutes 60

  @doc """
  Writes the plan item `id`. Options: `:due` (ISO 8601), exactly one of
  `:starts`, `:lane` and `:bridge`, `:base`, and the `:rev`, `:by` and
  `:surface` `Lagrange.Loop.Orchestrator.put/5` takes. A bridge names the
  change that retires it in `:retired_by`, a change of the base not archived,
  and `require_retired_by: true` (the command's) refuses a bridge without
  one (`coding-loop/FR-1898`).
  """
  @spec add(Path.t(), String.t(), keyword()) :: {:ok, struct()} | {:error, String.t()}
  def add(root, id, opts) do
    with {:ok, due} <- due(opts[:due]),
         {:ok, target, text} <- target(root, opts),
         {:ok, retiring} <- retired_by(root, target, opts) do
      Orchestrator.put(
        root,
        "plan",
        id,
        text,
        [data: Map.merge(%{"due" => DateTime.to_iso8601(due), "target" => target}, retiring)] ++
          Keyword.take(opts, [:rev, :by, :surface])
      )
    end
  end

  # `coding-loop/FR-1898`: a bridge names the change whose landing retires
  # its hand step, a change directory of the base that is not archived.
  defp retired_by(root, "bridge", opts) do
    case opts[:retired_by] do
      nil ->
        if opts[:require_retired_by],
          do:
            {:error,
             "plan add: --bridge takes --retired-by CHANGE, the change whose landing retires the hand step"},
          else: {:ok, %{}}

      change ->
        ref = base_ref(root, opts[:base])

        cond do
          archived?(root, ref, change) ->
            {:error,
             "plan add: --retired-by #{change} is archived on the base; a bridge needs a change still to land"}

          not change_dir?(root, ref, change) ->
            {:error,
             "plan add: --retired-by #{change} names no change directory under openspec/changes/ of the base"}

          true ->
            {:ok, %{"retired_by" => change}}
        end
    end
  end

  defp retired_by(_root, _target, opts) do
    if opts[:retired_by],
      do: {:error, "plan add: --retired-by CHANGE takes --bridge TEXT"},
      else: {:ok, %{}}
  end

  defp base_ref(root, base), do: Git.commit(root, base || Gatehouse.Base.ref(root)) || "HEAD"

  defp change_dir?(root, ref, change) do
    change != "archive" and change =~ @lane and
      match?(
        {:ok, "tree" <> _},
        Git.run(root, ["cat-file", "-t", "#{ref}:openspec/changes/#{change}"])
      )
  end

  @doc "Whether `change` is archived under `openspec/changes/archive` of `ref`."
  @spec archived?(Path.t(), String.t(), String.t()) :: boolean()
  def archived?(root, ref, change) do
    case Git.run(root, ["ls-tree", "--name-only", "#{ref}:openspec/changes/archive"]) do
      {:ok, out} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.any?(&(&1 == change or String.ends_with?(&1, "-" <> change)))

      _ ->
        false
    end
  end

  @doc """
  The `warning:` lines of `plan list` (`coding-loop/FR-1898`): one for each
  open bridge whose retiring change is archived on the base of `root`.
  """
  @spec bridge_warnings(Path.t(), [map()], String.t() | nil) :: [String.t()]
  def bridge_warnings(root, items, base \\ nil) do
    ref = base_ref(root, base)

    for %{state: state, retired_by: change, id: id} <- items,
        state != "done",
        change != nil,
        archived?(root, ref, change) do
      "warning: bridge #{id} outlived its change: #{change} is archived on the base; " <>
        "close it with plan done #{id} or move its step into the loop"
    end
  end

  defp due(nil),
    do:
      {:error, "plan add: --due TIME is required, an ISO 8601 time such as 2026-11-25T01:00:00Z"}

  defp due(text) do
    case DateTime.from_iso8601(text) do
      {:ok, due, _} ->
        {:ok, due}

      _ ->
        {:error, "plan add: --due #{text} is not an ISO 8601 time such as 2026-11-25T01:00:00Z"}
    end
  end

  defp target(root, opts) do
    given = for key <- [:starts, :lane, :bridge], Keyword.has_key?(opts, key), do: key

    case given do
      [:starts] -> starts(root, opts[:starts], opts[:base])
      [:lane] -> lane(opts[:lane])
      [:bridge] -> bridge(opts[:bridge])
      [] -> {:error, "plan add: give one of --starts CHANGE, --lane NAME or --bridge TEXT"}
      _ -> {:error, "plan add: give exactly one of --starts, --lane and --bridge"}
    end
  end

  defp starts(root, change, base) do
    case status(root, change, base) do
      status when status in ["approved", "in-progress"] ->
        {:ok, "change:" <> change, change}

      nil ->
        {:error,
         "plan add: --starts #{change} names no change on the base; check the name or approve it first"}

      status ->
        {:error,
         "plan add: --starts #{change} is #{status} on the base; only an approved or in-progress change can be started"}
    end
  end

  defp status(root, change, base) do
    ref = Git.commit(root, base || Gatehouse.Base.ref(root)) || "HEAD"
    path = "openspec/changes/#{change}/.openspec.yaml"

    with {:ok, text} <- Git.run(root, ["show", "#{ref}:#{path}"]),
         {:ok, meta} <- Metadata.parse(text) do
      Metadata.text(meta, "status")
    else
      _ -> nil
    end
  end

  defp lane(name) do
    if name =~ @lane,
      do: {:ok, "lane:" <> name, name},
      else:
        {:error,
         "plan add: --lane #{name} is not a lane name; use lowercase letters, digits and dashes"}
  end

  defp bridge(text) do
    if String.trim(text) == "",
      do:
        {:error, "plan add: --bridge needs the text of the step the person or orchestrator does"},
      else: {:ok, "bridge", String.trim(text)}
  end

  @doc "The minutes a plan item may stay late before it reaches the person."
  @spec escalate_minutes(keyword()) :: pos_integer()
  def escalate_minutes(config) do
    case config[:plan] do
      plan when is_list(plan) -> plan[:escalate_minutes] || @escalate_minutes
      _ -> @escalate_minutes
    end
  end

  @doc """
  The plan entries of `root` as maps `%{entry, id, due, target, text, state,
  late}`, oldest first, with their state: `waiting`, `started`, `overdue`,
  `escalated` or `done`. `late` is the minutes past the due time, 0 when
  not yet due. Options: `:now`, `:claims` and `:running` (the watch's own
  reads, else read here).
  """
  @spec items(Path.t(), keyword()) :: [map()]
  def items(root, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    entries = Orchestrator.list(root, kind: "plan")
    ctx = context(root, entries, opts)

    for entry <- entries do
      data = entry.data || %{}
      due = parse(data["due"])
      target = data["target"]

      %{
        entry: entry,
        id: entry.key,
        due: due,
        target: target,
        retired_by: data["retired_by"],
        text: entry.text,
        state: state(entry, due, target, now, ctx),
        late: late(due, now)
      }
    end
  end

  defp context(root, entries, opts) do
    open = Enum.reject(entries, &(&1.state == "done"))
    targets = for e <- open, t = (e.data || %{})["target"], do: t

    %{
      claims:
        opts[:claims] ||
          if(Enum.any?(targets, &String.starts_with?(&1, "change:")),
            do: Claims.read(root),
            else: %{}
          ),
      running: opts[:running] || running(root),
      lanes: for(e <- Orchestrator.list(root, kind: "lane"), into: MapSet.new(), do: e.key),
      escalated: items_of(root, "plan_escalated")
    }
  end

  @doc """
  The plan figures of one ISO week by due time (`coding-loop/FR-880`): items
  due, started by their due time, the share in percent, the count escalated,
  and whether the week misses (share under 95 or any escalated).
  """
  @spec week(Path.t(), String.t()) :: map()
  def week(root, label) do
    due = due_by_item(root)
    in_week = for {id, at} <- due, week_label(at) == label, into: %{}, do: {id, at}

    on_time =
      for e <- events_of(root, "plan_started"),
          Map.has_key?(in_week, e.data["item"]),
          started = parse(e.data["at"]),
          started != nil,
          DateTime.compare(started, in_week[e.data["item"]]) != :gt,
          into: MapSet.new(),
          do: e.data["item"]

    escalated =
      root
      |> events_of("plan_escalated")
      |> Enum.map(& &1.data["item"])
      |> Enum.uniq()
      |> Enum.count(&Map.has_key?(in_week, &1))

    total = map_size(in_week)
    share = if total > 0, do: round(100 * MapSet.size(on_time) / total)

    %{
      "plan_due" => total,
      "plan_on_time" => MapSet.size(on_time),
      "plan_share" => share,
      "plan_escalated" => escalated,
      "plan_miss" => (share != nil and share < 95) or escalated > 0
    }
  end

  defp due_by_item(root) do
    for kind <- ["plan_missed", "plan_started"],
        e <- events_of(root, kind),
        at = parse(e.data["due"]),
        at,
        into: %{},
        do: {e.data["item"], at}
  end

  defp events_of(root, kind),
    do: Event |> Ash.Query.filter(repo_root == ^root and kind == ^kind) |> Ash.read!()

  defp week_label(at) do
    {y, w} = at |> DateTime.to_date() |> Date.to_erl() |> :calendar.iso_week_number()
    "#{y}-W#{String.pad_leading(to_string(w), 2, "0")}"
  end

  defp running(root) do
    for l <- Watch.live(root), c <- l.changes, into: MapSet.new(), do: c
  end

  defp items_of(root, kind) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == ^kind)
    |> Ash.read!()
    |> MapSet.new(& &1.data["item"])
  end

  defp state(%{state: "done"}, _due, _target, _now, _ctx), do: "done"

  defp state(entry, due, target, now, ctx) do
    cond do
      started?(target, ctx) -> "started"
      is_nil(due) -> "waiting"
      MapSet.member?(ctx.escalated, entry.key) -> "escalated"
      DateTime.compare(due, now) != :gt -> "overdue"
      true -> "waiting"
    end
  end

  defp started?("change:" <> change, ctx),
    do: Map.has_key?(ctx.claims, change) or MapSet.member?(ctx.running, change)

  defp started?("lane:" <> name, ctx), do: MapSet.member?(ctx.lanes, name)
  defp started?(_target, _ctx), do: false

  defp late(nil, _now), do: 0
  defp late(due, now), do: max(div(DateTime.diff(now, due), 60), 0)

  defp parse(nil), do: nil

  defp parse(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  @doc "One item as a `plan list` line."
  @spec line(map()) :: String.t()
  def line(item) do
    due = if item.due, do: DateTime.to_iso8601(item.due), else: "no due time"
    retiring = if r = item[:retired_by], do: "\tretired by #{r}", else: ""

    "#{item.id}\t#{item.state}\tdue #{due}\t#{item.target || "no target"}\t#{item.text}#{retiring}"
  end

  @doc """
  The open plan entries of `root` as brief lines, the overdue ones first with
  their minutes late (`coding-loop/FR-879`), then the rest oldest first.
  """
  @spec brief_lines(Path.t(), DateTime.t()) :: [String.t()]
  def brief_lines(root, now) do
    {overdue, rest} =
      root
      |> items(now: now)
      |> Enum.reject(&(&1.state == "done"))
      |> Enum.split_with(&(&1.state in ["overdue", "escalated"]))

    Enum.map(
      Enum.sort_by(overdue, &(-&1.late)),
      &(Orchestrator.line(&1.entry) <> " (overdue #{&1.late} min)")
    ) ++
      Enum.map(rest, &Orchestrator.line(&1.entry))
  end

  @doc "The overdue items of `items/1`, as `status` and the brief show them."
  @spec overdue([map()]) :: [map()]
  def overdue(items), do: Enum.filter(items, &(&1.state in ["overdue", "escalated"]))

  @doc """
  The `warning:` lines `status` prints (`coding-loop/FR-878`,
  `coding-loop/FR-879`): one per overdue item, and one for each of them that
  reached no one because no alert channel is set.
  """
  @spec warnings(Path.t(), keyword()) :: String.t()
  def warnings(root, opts \\ []) do
    items = root |> items(opts) |> overdue()

    case items do
      [] ->
        ""

      _ ->
        unrouted = items_of(root, "alert_unrouted")

        Enum.map_join(items, "", fn item ->
          "warning: plan #{item.id} overdue #{item.late} min (#{item.target})\n" <>
            if MapSet.member?(unrouted, item.id),
              do:
                "warning: plan #{item.id} reached no one: neither on_wait nor LAGRANGE_REACT_ALERT is set\n",
              else: ""
        end) <> "\n"
    end
  end

  @doc """
  The watch's due pass over the open plan entries of `root`
  (`coding-loop/FR-877`, `coding-loop/FR-878`): opens the inbox item
  `plan:ID` for each one past due and not started, sends it to the person
  once it has been late `escalate_minutes`, records one `plan_started`,
  `plan_missed` and `plan_escalated` event per item, and closes the items
  of the ones started or done. Options: `:now`, `:claims`, `:running`.
  """
  @spec tick(Path.t(), keyword(), keyword()) :: :ok
  def tick(root, config, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    items = root |> items(Keyword.put(opts, :now, now)) |> Enum.reject(&(&1.state == "done"))
    seen = %{started: items_of(root, "plan_started"), missed: items_of(root, "plan_missed")}

    keep =
      for item <- items, item.due != nil, reduce: [] do
        keep ->
          cond do
            item.state == "started" ->
              once(root, seen.started, "plan_started", item, %{"at" => DateTime.to_iso8601(now)})
              keep

            item.state in ["overdue", "escalated"] ->
              raise_item(root, config, item, now, seen)
              ["plan:" <> item.id | keep]

            true ->
              keep
          end
      end

    Inbox.close(root, "plan:", keep)
  end

  defp raise_item(root, config, item, now, seen) do
    key = "plan:" <> item.id

    Inbox.open(root, %{
      kind: "plan",
      addressee: "orchestrator",
      change: change(item.target),
      key: key,
      reason: reason(item),
      data: %{"item" => item.id, "due" => DateTime.to_iso8601(item.due), "target" => item.target}
    })

    once(root, seen.missed, "plan_missed", item, %{})

    if item.state == "overdue" and item.late >= escalate_minutes(config),
      do: escalate(root, config, item, now)
  end

  defp escalate(root, config, item, now) do
    Inbox.escalate(root, "plan:" <> item.id)

    input = %{
      "kind" => "plan",
      "change" => change(item.target),
      "reason" => reason(item),
      "data" => %{"item" => item.id}
    }

    wait = Inbox.notify(root, config, input)
    alert = react_alert(item)

    if wait == {:error, :missing} and alert == :unset,
      do: record(root, "alert_unrouted", item, %{"at" => DateTime.to_iso8601(now)})

    record(root, "plan_escalated", item, %{"at" => DateTime.to_iso8601(now)})
  end

  defp react_alert(item) do
    case Lagrange.Env.get("LAGRANGE_REACT_ALERT") do
      cmd when cmd in [nil, ""] ->
        :unset

      cmd ->
        Lagrange.Loop.Spawn.cmd(cmd, ["send", "critical", "plan:" <> item.id, reason(item)],
          deadline: 60_000,
          stderr_to_stdout: true
        )

        :sent
    end
  rescue
    _ -> :failed
  end

  defp reason(item) do
    what =
      case item.target do
        "change:" <> change -> "change #{change} not started"
        "lane:" <> name -> "lane #{name} not started"
        _ -> item.text
      end

    "plan #{item.id} is #{item.late} min past its due time: #{what}"
  end

  defp change("change:" <> change), do: change
  defp change(_target), do: nil

  defp once(root, seen, kind, item, data) do
    unless MapSet.member?(seen, item.id),
      do: record(root, kind, item, Map.put(data, "due", DateTime.to_iso8601(item.due)))
  end

  defp record(root, kind, item, data) do
    Ash.create!(
      Event,
      %{repo_root: root, kind: kind, data: Map.put(data, "item", item.id)},
      action: :record
    )
  end
end
