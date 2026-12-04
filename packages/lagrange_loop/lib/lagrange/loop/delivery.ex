defmodule Lagrange.Loop.Delivery do
  @moduledoc """
  The delivery of a recorded answer (`coding-loop/FR-462`): a run's ask
  whose item `Lagrange.Loop.Decide` left open and decided is answered
  through `Lagrange.Loop.Runner.answer/4` with the recorded text, and the
  item closes once the run left its ask. A delivery that ends with the run
  still waiting records `delivery_failed`, keeps the decision for the
  watch to try again, and after the third failure of one decision clears
  it and names the fault on the item, so the ask waits for a new answer.
  The delivery's command records `delivery_began` once Mix has started it,
  before the run's turn, so the watch tells a delivery that never began
  from one that runs (`coding-loop/FR-1976`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Decide, Runner}
  alias Lagrange.Loop.Store.{Event, Item, TaskRun}

  @tries 3
  @kinds ["delivery_started", "delivery_began", "delivery_failed"]

  @doc "The open, decided asks of `root` with their runs, oldest decision first: `[{run, item}]`."
  @spec recorded(Path.t()) :: [{struct(), struct()}]
  def recorded(root) do
    items =
      Item
      |> Ash.Query.filter(
        repo_root == ^root and is_nil(closed_at) and not is_nil(decision) and
          fragment("? LIKE 'ask:%'", target)
      )
      |> Ash.Query.sort(decided_at: :asc)
      |> Ash.read!()

    ids = Enum.map(items, &run_id/1)
    runs = TaskRun |> Ash.Query.filter(id in ^ids) |> Ash.read!() |> Map.new(&{&1.id, &1})
    for item <- items, run = runs[run_id(item)], do: {run, item}
  end

  @doc """
  Delivers the recorded answer of the run of `root` whose id starts with
  `prefix`, with `opts` as `Lagrange.Loop.Runner.answer/4`'s options; a
  decision by `rule:NAME` is answered as that rule, and one of a cause
  (`coding-loop/FR-433`) with the cause's ID. `{:ok, outcome}` or
  `{:error, text}`.
  """
  @spec deliver(Path.t(), String.t(), keyword()) :: {:ok, atom()} | {:error, String.t()}
  def deliver(root, prefix, opts) do
    root = Path.expand(root)

    case Enum.find(recorded(root), fn {run, _item} -> String.starts_with?(run.id, prefix) end) do
      nil ->
        {:error, "run #{prefix} holds no recorded answer in #{Path.basename(root)}"}

      {run, item} ->
        rule = if rule?(item.decided_by), do: [answered_by: item.decided_by], else: []
        cause = if id = item.data["cause"], do: [cause: id], else: []
        began(root, {run, item})

        case answer(root, run, item, opts ++ rule ++ cause) do
          {:error, reason} = error ->
            failed(root, {run, item}, reason, waits: Runner.slot_wait?(reason))
            error

          result ->
            Ash.update!(item, %{}, action: :close)
            result
        end
    end
  end

  # A delivery that raises or exits still ends with a recorded result.
  defp answer(root, run, item, opts) do
    Runner.answer(root, run.id, item.decision, opts)
  catch
    kind, reason ->
      {:error, "answer: #{Exception.format_banner(kind, reason, __STACKTRACE__)}"}
  end

  @doc "Records that a delivery of `{run, item}` started under `owner`, a unit name or an OS pid."
  @spec started(Path.t(), {struct(), struct()}, String.t()) :: :ok
  def started(root, {run, item}, owner) do
    record(root, {run, item}, "delivery_started", %{"owner" => owner})
    :ok
  end

  @doc "Records that the delivery of `{run, item}` began its command, past Mix's start."
  @spec began(Path.t(), {struct(), struct()}) :: :ok
  def began(root, {run, item}) do
    record(root, {run, item}, "delivery_began", %{"pid" => System.pid()})
    :ok
  end

  @doc """
  Records a failed delivery of `{run, item}` with `reason`; at the third
  failure of the decision, clears it and names the fault on the item.
  With `waits: true` (no free slot, or the host ended it) the delivery
  waits in line and counts towards no try. `:retry` or `:reopened`.
  """
  @spec failed(Path.t(), {struct(), struct()}, String.t(), keyword()) :: :retry | :reopened
  def failed(root, {run, item}, reason, opts \\ []) do
    waits = opts[:waits] == true
    record(root, {run, item}, "delivery_failed", %{"reason" => reason, "waits" => waits})

    tries =
      for e <- events(root, {run, item}),
          e.kind == "delivery_failed",
          e.data["waits"] != true,
          do: e

    if waits or length(tries) < @tries do
      :retry
    else
      Decide.undecide(root, {:run, run.id})

      Ash.update!(
        Ash.get!(Item, item.id),
        %{
          reason:
            "#{run.ask}\n\nThe answer #{inspect(item.decision)} by #{item.decided_by} was " <>
              "not delivered after #{@tries} tries: #{reason}"
        },
        action: :revise
      )

      :reopened
    end
  end

  @doc """
  The newest `delivery_started` or `delivery_failed` event of the decision
  `item` holds on `run`, or `nil`.
  """
  @spec last(Path.t(), {struct(), struct()}) :: struct() | nil
  def last(root, {run, item}),
    do: events(root, {run, item}) |> Enum.reject(&(&1.kind == "delivery_began")) |> List.last()

  @doc "Whether the newest delivery of the decision `item` holds on `run` began its command."
  @spec began?(Path.t(), {struct(), struct()}) :: boolean()
  def began?(root, {run, item}),
    do: match?(%{kind: "delivery_began"}, List.last(events(root, {run, item})))

  @doc "The unit names among `units` that a delivery of `root` started under."
  @spec owned(Path.t(), [String.t()]) :: [String.t()]
  def owned(_root, []), do: []

  def owned(root, units) do
    Event
    |> Ash.Query.filter(
      repo_root == ^root and kind == "delivery_started" and
        fragment("?->>'owner'", data) in ^units
    )
    |> Ash.read!()
    |> Enum.map(& &1.data["owner"])
    |> Enum.uniq()
  end

  defp events(root, {run, item}) do
    at = DateTime.to_iso8601(item.decided_at)

    Event
    |> Ash.Query.filter(
      repo_root == ^root and task_run_id == ^run.id and kind in ^@kinds and
        fragment("?->>'item'", data) == ^item.id and
        fragment("?->>'decided_at'", data) == ^at
    )
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!()
  end

  defp record(root, {run, item}, kind, data) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: kind,
        data:
          Map.merge(data, %{
            "item" => item.id,
            "decided_at" => DateTime.to_iso8601(item.decided_at),
            "by" => item.decided_by
          })
      },
      action: :record
    )
  end

  defp run_id("ask:" <> id), do: id
  defp run_id(%{target: target}), do: run_id(target)

  defp rule?(by), do: is_binary(by) and String.starts_with?(by, "rule:")
end
