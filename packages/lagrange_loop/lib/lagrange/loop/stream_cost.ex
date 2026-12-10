defmodule Lagrange.Loop.StreamCost do
  @moduledoc """
  The stream breaker (`coding-loop/FR-031`): over the last `cost_window`
  ended task runs of a stream, each counted once (`coding-loop/FR-282`), a
  median of tokens per converged task above `cost_ceiling`, or a share of
  runs a coder parked (`coding-loop/FR-1944`) above `park_ceiling`. The
  cost ceiling places the hold `stream:<name>`; the park ceiling places none
  and opens one `fix` item per stream naming its ratio
  (`coding-loop/FR-1958`). A window with fewer tasks than `cost_window`
  holds nothing, and a burst of changes is volume, which is never read.
  Tokens per converged task are the `closed` event's `tokens`: input,
  cache-creation, cache-read and output tokens of the task's turns
  (`coding-loop/FR-022`); a task with no `closed` event adds none. Only `resume --stream NAME` lifts it, and the
  window then counts from the lift.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Hold, TaskRun}

  @doc "The stream of `row`: its `stream:`, else the change itself."
  @spec name(map()) :: String.t()
  def name(row), do: Map.get(row, :stream) || row.id

  @doc """
  The reason `row` is held in `ctx`: its change's hold (`:changes`,
  `coding-loop/FR-282`) or its stream's, or `nil`.
  """
  @spec held(map(), map()) :: String.t() | nil
  def held(row, ctx),
    do: Map.get(ctx[:changes] || %{}, row.id) || Map.get(ctx[:streams] || %{}, name(row))

  @doc """
  Reads each stream of `rows` against the ceilings of `config`, places the
  hold of a stream over the cost ceiling, opens the fix item of a stream
  over the park ceiling, and returns the reason by name of the streams held
  in `root`.
  """
  @spec check(Path.t(), [map()], keyword()) :: %{String.t() => String.t()}
  def check(root, rows, config) do
    holds = holds(root)

    rows
    |> Enum.map(&name/1)
    |> Enum.uniq()
    |> Enum.reject(&Map.has_key?(holds, &1))
    |> Enum.reduce(holds, fn stream, holds ->
      case breach(root, stream, config) do
        nil ->
          holds

        {:park, reason, share} ->
          fix(root, stream, reason, share, config[:park_ceiling])
          holds

        {:cost, reason} ->
          Map.put(holds, stream, place(root, stream, reason))
      end
    end)
  end

  defp fix(root, stream, reason, share, ceiling) do
    Inbox.open(root, %{
      kind: "fix",
      addressee: "orchestrator",
      reason: reason <> ": find what parks its tasks and fix it; the stream keeps running",
      evidence: "the closed and verdict events of stream #{stream}",
      key: "stream:park:" <> stream,
      data: %{"stream" => stream, "ratio" => share, "park_ceiling" => ceiling}
    })
  end

  @doc "Lifts the holds of `stream` in `root` for `by`; `{:ok, holds lifted}`."
  @spec resume(Path.t(), String.t(), String.t()) :: {:ok, non_neg_integer()}
  def resume(root, stream, by) do
    lifted =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(target == ^"stream:#{stream}" and repo_root == ^root)
      |> Ash.read!()
      |> Enum.map(&Ash.update!(&1, %{lifted_by: by}, action: :lift))

    {:ok, length(lifted)}
  end

  defp holds(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(repo_root == ^root and like(target, "stream:%"))
    |> Ash.read!()
    |> Map.new(fn %{target: "stream:" <> stream, reason: reason} -> {stream, reason} end)
  end

  defp place(root, stream, reason) do
    reason = "held: #{reason}"

    Ash.create!(
      Hold,
      %{
        repo_root: root,
        target: "stream:#{stream}",
        reason: reason,
        by: "loop",
        lifts: "resume --stream #{stream}"
      },
      action: :place
    )

    reason
  end

  defp breach(root, stream, config) do
    window = tasks(root, stream, config[:cost_window])
    if length(window) >= config[:cost_window], do: judge(stream, window, config)
  end

  defp judge(stream, window, config) do
    parked = Enum.count(window, &(&1.kind != "closed"))
    share = parked / length(window)
    tokens = for %{kind: "closed"} = e <- window, do: e.data["tokens"] || 0
    median = median(tokens)

    cond do
      config[:cost_ceiling] && median && median > config[:cost_ceiling] ->
        {:cost,
         "stream #{stream} spends a median of #{median} tokens per converged task, over cost_ceiling #{config[:cost_ceiling]}"}

      share > config[:park_ceiling] ->
        {:park,
         "stream #{stream} parks #{share} of its last #{length(window)} tasks, over park_ceiling #{config[:park_ceiling]}",
         share}

      true ->
        nil
    end
  end

  defp tasks(root, stream, size) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      (fragment("?->>'stream'", data) == ^stream or
         (fragment("(?->>'stream') IS NULL", data) and change == ^stream)) and
        kind in ["closed", "verdict", "harness_fault"]
    )
    |> since(lifted_at(root, stream))
    |> Ash.read!()
    |> ran()
    |> Enum.reverse()
    |> Enum.uniq_by(&(&1.task_run_id || &1.seq))
    |> own()
    |> Enum.take(size)
  end

  # `coding-loop/FR-2048`: a run with a turn the agent never ran leaves the window.
  defp ran(events) do
    empty =
      for %{kind: "harness_fault", task_run_id: id, data: %{"class" => "empty_turn"}} <- events,
          id,
          into: MapSet.new(),
          do: id

    Enum.reject(events, &MapSet.member?(empty, &1.task_run_id))
  end

  # `coding-loop/FR-1944`: only a coder's park holds a stream. A harness fault, a
  # park the machine or a wait caused (its run's kind, an `environment`,
  # `blocked_kind` or `hold` in its data, the runner's base or machine ask)
  # leaves the window.
  defp own(events) do
    ids = for e <- events, e.kind == "verdict", e.task_run_id, do: e.task_run_id

    kinds =
      if ids == [],
        do: %{},
        else: Map.new(TaskRun |> Ash.Query.filter(id in ^ids) |> Ash.read!(), &{&1.id, &1.kind})

    Enum.filter(events, fn
      %{kind: "closed"} -> true
      %{kind: "verdict", data: data} = e -> coder?(data, kinds[e.task_run_id])
      _harness_fault -> false
    end)
  end

  # The runner's own asks on a moved base or a machine fault predate the run kinds.
  @machine_asks ["the base ", "the machine "]

  defp coder?(data, kind),
    do:
      kind in [nil, "agent"] and data["verdict"] != "held" and
        not Enum.any?(~w(environment blocked_kind hold), &Map.has_key?(data, &1)) and
        not String.starts_with?(data["ask"] || "", @machine_asks)

  defp since(query, nil), do: query
  defp since(query, at), do: Ash.Query.filter(query, inserted_at > ^at)

  defp lifted_at(root, stream) do
    Hold
    |> Ash.Query.filter(
      repo_root == ^root and target == ^"stream:#{stream}" and not is_nil(lifted_at)
    )
    |> Ash.read!()
    |> Enum.map(& &1.lifted_at)
    |> Enum.max(DateTime, fn -> nil end)
  end

  defp median([]), do: nil

  defp median(values) do
    sorted = Enum.sort(values)
    mid = div(length(sorted), 2)

    if rem(length(sorted), 2) == 1,
      do: Enum.at(sorted, mid),
      else: round((Enum.at(sorted, mid - 1) + Enum.at(sorted, mid)) / 2)
  end
end
