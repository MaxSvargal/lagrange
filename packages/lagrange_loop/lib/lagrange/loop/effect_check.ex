defmodule Lagrange.Loop.EffectCheck do
  @moduledoc """
  The watch's check of a landed change's expected effect
  (`coding-loop/FR-1626`). Each landing in the land log whose change names
  an `effect:` (`Gatehouse.OpenSpec.Effect`) at its merge gets one
  `effect_plan` event, due `after` past the landing's time. At the first
  tick at or after the due time the source is read once and one `effect`
  event records the change, the expected `op value`, the value read and
  the outcome: `met`, `missed`, or `unmeasured` with the reason. `missed`
  and `unmeasured` open one item `effect:CHANGE` for the orchestrator; an
  entry with an `effect` event is not checked again.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.{Effect, Metadata}
  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.{Git, Inbox}
  alias Lagrange.Loop.Store.Event

  @window 500
  @command_timeout_ms 60_000

  @type outcome :: %{change: String.t(), outcome: String.t(), read: number() | nil}

  @doc """
  Plans the effects of new landings in `root` and checks the entries due
  at `opts[:now]` (default now). `opts[:commands]` are the host profile's
  `effect_commands:` (name to argv); `opts[:read]` replaces the source
  reader, `fn source, entry -> {:ok, number} | {:error, reason} end`.
  The outcomes written, oldest entry first.
  """
  @spec tick(Path.t(), keyword() | nil, keyword()) :: [outcome()]
  def tick(root, config, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    landings = Store.outcomes(Store.dir(root), @window)
    events = events(root)
    plan(root, landings, events)

    read = opts[:read] || (&read(&1, &2, landings, opts[:commands] || []))

    for entry <- due(events(root), now) do
      check(root, config, entry, read)
    end
  end

  defp plan(root, landings, events) do
    planned = MapSet.new(for %{kind: "effect_plan", data: data} <- events, do: data["merge"])

    for %{"outcome" => "landed", "change" => change, "merge" => merge, "time" => time} <- landings,
        is_binary(change) and is_binary(merge),
        not MapSet.member?(planned, merge),
        {:ok, landed, _} <- [DateTime.from_iso8601(time)],
        {:ok, effect} <- [effect(root, merge, change)] do
      due = DateTime.add(landed, effect.after_seconds, :second)

      Ash.create!(
        Event,
        %{
          repo_root: root,
          kind: "effect_plan",
          data: %{
            "change" => change,
            "merge" => merge,
            "landed" => time,
            "due" => DateTime.to_iso8601(due),
            "metric" => effect.metric,
            "op" => effect.op,
            "value" => effect.value,
            "source" => Effect.source_text(effect)
          }
        },
        action: :record
      )
    end
  end

  defp due(events, now) do
    checked = MapSet.new(for %{kind: "effect", data: data} <- events, do: data["merge"])

    for %{kind: "effect_plan", data: data} <- events,
        not MapSet.member?(checked, data["merge"]),
        {:ok, due, _} <- [DateTime.from_iso8601(data["due"])],
        DateTime.compare(now, due) != :lt,
        do: data
  end

  defp check(root, config, entry, read) do
    expected = "#{entry["op"]} #{entry["value"]}"
    effect = %{op: entry["op"], value: entry["value"]}

    {outcome, value, reason} =
      case read.(entry["source"], entry) do
        {:ok, value} when is_number(value) ->
          if Effect.met?(effect, value), do: {"met", value, nil}, else: {"missed", value, nil}

        {:ok, other} ->
          {"unmeasured", nil, "#{entry["source"]} gave #{inspect(other)}, not a number"}

        {:error, reason} ->
          {"unmeasured", nil, reason}
      end

    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "effect",
        data: %{
          "change" => entry["change"],
          "merge" => entry["merge"],
          "metric" => entry["metric"],
          "expected" => expected,
          "read" => value,
          "outcome" => outcome,
          "reason" => reason
        }
      },
      action: :record
    )

    if outcome != "met", do: alert(root, config, entry, expected, value, reason)
    %{change: entry["change"], outcome: outcome, read: value}
  end

  defp alert(root, config, entry, expected, value, reason) do
    read = if value == nil, do: "no value (#{reason})", else: "#{value}"

    Inbox.alert(root, config, %{
      kind: "effect",
      addressee: "orchestrator",
      change: entry["change"],
      reason:
        "the effect of #{entry["change"]} on #{entry["metric"]} was expected #{expected} " <>
          "by #{entry["due"]}, read #{read} from #{entry["source"]}",
      evidence: "the effect events of #{root} and the land log",
      key: "effect:" <> entry["change"],
      data: %{"expected" => expected, "read" => value, "merge" => entry["merge"]}
    })
  end

  @doc """
  The value of `source` for `entry`: `land_log:train_minutes` is the median
  minutes from queue to landing of the landings in `landings` since the
  entry's own, `command:NAME` the first number the declared command prints
  on a zero exit. A source with no reader, a command not declared or one
  that exits non-zero gives `{:error, reason}`.
  """
  @spec read(String.t(), map(), [map()], keyword() | map()) ::
          {:ok, number()} | {:error, String.t()}
  def read("land_log:train_minutes", entry, landings, _commands) do
    leads =
      for %{"outcome" => "landed", "time" => time, "lead_s" => lead} <- landings,
          is_number(lead),
          time >= entry["landed"],
          do: lead / 60

    case Enum.sort(leads) do
      [] -> {:error, "the land log holds no landing since #{entry["landed"]}"}
      sorted -> {:ok, Float.round(Enum.at(sorted, div(length(sorted), 2)), 1)}
    end
  end

  def read("command:" <> name, _entry, _landings, commands) do
    case Enum.find(commands, fn {key, _argv} -> to_string(key) == name end) do
      {_key, [exe | args]} -> command(name, exe, args)
      _ -> {:error, "the host profile's `effect_commands:` does not declare #{name}"}
    end
  end

  def read(source, _entry, _landings, _commands),
    do: {:error, "no reader of #{source} on this host"}

  defp command(name, exe, args) do
    task =
      Task.async(fn ->
        try do
          Lagrange.Loop.Spawn.cmd(exe, args, stderr_to_stdout: true, deadline: 300_000)
        rescue
          error -> {Exception.message(error), 127}
        end
      end)

    case Task.yield(task, @command_timeout_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, {out, 0}} ->
        case Regex.run(~r/-?\d+(?:\.\d+)?/, out) do
          [number] -> {:ok, number(number)}
          nil -> {:error, "command #{name} printed no number"}
        end

      {:ok, {_out, status}} ->
        {:error, "command #{name} exited #{status}"}

      _ ->
        {:error, "command #{name} ran past #{div(@command_timeout_ms, 1_000)} s"}
    end
  end

  defp number(text) do
    case Integer.parse(text) do
      {n, ""} -> n
      _ -> String.to_float(text)
    end
  end

  # The effect the change names at `merge`, under `openspec/changes/CHANGE`
  # or, archived by the landing, `openspec/changes/archive/*-CHANGE`.
  defp effect(root, merge, change) do
    changes = Path.join(openspec_root(root), "changes")

    with {:ok, text} <- yaml(root, merge, changes, change),
         {:ok, metadata} <- Metadata.parse(text),
         {:ok, effect} <- Effect.parse(metadata) do
      {:ok, effect}
    else
      _ -> :none
    end
  end

  defp yaml(root, merge, changes, change) do
    case Git.run(root, ["show", "#{merge}:#{changes}/#{change}/.openspec.yaml"]) do
      {:ok, text} ->
        {:ok, text}

      {:error, _} ->
        with {:ok, listing} <-
               Git.run(root, ["ls-tree", "-d", "--name-only", merge, "#{changes}/archive/"]),
             dir when is_binary(dir) <-
               listing |> String.split("\n") |> Enum.find(&String.ends_with?(&1, "-" <> change)) do
          Git.run(root, ["show", "#{merge}:#{dir}/.openspec.yaml"])
        else
          _ -> :none
        end
    end
  end

  defp openspec_root(root) do
    Gatehouse.OpenSpec.settings(root)[:root] || "openspec"
  rescue
    _ -> "openspec"
  end

  defp events(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind in ["effect_plan", "effect"])
    |> Ash.read!()
  end
end
