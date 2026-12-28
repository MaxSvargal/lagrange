defmodule Lagrange.Loop.Delivery do
  @moduledoc """
  The delivery of a recorded answer (`coding-loop/FR-462`): a run's ask
  whose item `Lagrange.Loop.Decide` left open and decided is answered
  through `Lagrange.Loop.Runner.answer/4` with the recorded text, and the
  item closes once the run left its ask. A delivery that ends with the run
  still waiting records `delivery_failed`, keeps the decision for the
  watch to try again with a backoff (`due?/3`), and after the third failure
  of one decision clears it, names the fault on the item and raises one
  `harness:delivery:` item for the orchestrator (`coding-loop/FR-10180`). A
  decision whose last two deliveries failed on one cause under the code the
  watch still runs raises that item at once and is not due again until the
  watch runs other code or the ask is answered again.
  The delivery's command records `delivery_began` once Mix has started it,
  before the run's turn, so the watch tells a delivery that never began
  from one that runs (`coding-loop/FR-1976`).
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.{Crashes, Decide, Inbox, Runner, Tasks}
  alias Lagrange.Loop.Store.{Event, Item, TaskRun}

  @tries 3
  @kinds ["delivery_started", "delivery_began", "delivery_failed"]

  @doc "The open, decided asks of `root` with their runs, oldest decision first: `[{run, item}]`."
  @spec recorded(Path.t()) :: [{struct(), struct()}]
  def recorded(root) do
    decided() |> Ash.Query.filter(repo_root == ^root) |> with_runs()
  end

  @doc """
  The open asks of every root decided before `at` with no delivery started
  since their decision (`coding-loop/FR-2155`), with their runs, oldest first.
  """
  @spec undelivered(DateTime.t()) :: [{struct(), struct()}]
  def undelivered(at) do
    late = decided() |> Ash.Query.filter(decided_at <= ^at) |> with_runs()
    ids = for {run, _item} <- late, do: run.id

    started =
      Event
      |> Ash.Query.filter(task_run_id in ^ids and kind == "delivery_started")
      |> Ash.Query.sort(seq: :asc)
      |> Ash.read!()
      |> Map.new(&{&1.task_run_id, &1.inserted_at})

    Enum.reject(late, fn {run, item} ->
      at = started[run.id]
      at && not DateTime.before?(at, item.decided_at)
    end)
  end

  defp decided do
    Item
    |> Ash.Query.filter(
      is_nil(closed_at) and not is_nil(decision) and fragment("? LIKE 'ask:%'", target)
    )
    |> Ash.Query.sort(decided_at: :asc)
  end

  defp with_runs(query) do
    items = Ash.read!(query)
    ids = Enum.map(items, &run_id/1)
    runs = TaskRun |> Ash.Query.filter(id in ^ids) |> Ash.read!() |> Map.new(&{&1.id, &1})
    for item <- items, run = runs[run_id(item)], do: {run, item}
  end

  @doc """
  Delivers the recorded answer of the run of `root` whose id starts with
  `prefix`, with `opts` as `Lagrange.Loop.Runner.answer/4`'s options; a
  decision by `rule:NAME` is answered as that rule, and one of a cause
  (`coding-loop/FR-433`) with the cause's ID. A run blocked on a skip reason or
  a person-red check is withdrawn instead (`coding-loop/FR-740`), and so is
  a run that can never resume (`Lagrange.Loop.Runner.left/2`), with its reason:
  `{:ok, :withdrawn}`. `{:ok, outcome}` or `{:error, text}`.
  """
  @spec deliver(Path.t(), String.t(), keyword()) :: {:ok, atom()} | {:error, String.t()}
  def deliver(root, prefix, opts) do
    root = Path.expand(root)

    case Enum.find(recorded(root), fn {run, _item} -> String.starts_with?(run.id, prefix) end) do
      nil ->
        {:error, "run #{prefix} holds no recorded answer in #{Path.basename(root)}"}

      {run, item} ->
        cond do
          why = Runner.left(root, run) ->
            Inbox.withdraw_run(root, run, why)
            {:ok, :withdrawn}

          line = blocked(root, run) ->
            Inbox.withdraw_run(root, run, "blocked: #{line}; the picker takes the task again")
            {:ok, :withdrawn}

          true ->
            answer(root, {run, item}, opts)
        end
    end
  end

  defp answer(root, {run, item}, opts) do
    began(root, {run, item})
    rule = if rule?(item.decided_by), do: [answered_by: item.decided_by], else: []
    cause = if id = item.data["cause"], do: [cause: id], else: []

    case call_answer(root, run, item, opts ++ rule ++ cause) do
      {:error, reason} = error ->
        failed(root, {run, item}, reason, waits: Runner.wait?(reason))
        error

      result ->
        Ash.update!(item, %{}, action: :close)
        result
    end
  end

  # `coding-loop/FR-740`: an ask that is one of the picker's current skip reasons for
  # its task, or a person-red ask, waits on no answer; its first line, else `nil`.
  defp blocked(root, run) do
    lines = run.ask |> to_string() |> String.split("\n") |> Enum.map(&String.trim/1)
    {_runs, skipped} = Tasks.pick(root, run.change)
    reasons = for {%{id: id}, reason} <- skipped, id == run.task, do: reason

    if Enum.any?(lines, &(&1 in reasons)) or person_red?(root, run), do: List.first(lines)
  end

  defp person_red?(root, run) do
    Enum.any?(
      Inbox.items(root),
      &(&1.task == run.task and is_binary(&1.key) and
          String.starts_with?(&1.key, "person-red:#{run.change}:"))
    )
  end

  # A delivery that raises or exits still ends with a recorded result, its run waiting again.
  defp call_answer(root, run, item, opts) do
    Runner.answer(root, run.id, item.decision, opts)
  catch
    kind, reason ->
      left = Ash.get!(TaskRun, run.id)

      if left.state == :running,
        do: Ash.update!(left, Map.take(run, [:ask, :ref, :session_id]), action: :park)

      {:error, "answer: #{Exception.format_banner(kind, reason, __STACKTRACE__)}"}
  end

  @doc "Records that a delivery of `{run, item}` started under `owner`, a unit name or an OS pid."
  @spec started(Path.t(), {struct(), struct()}, String.t()) :: :ok
  def started(root, {run, item}, owner) do
    record(root, {run, item}, "delivery_started", %{"owner" => owner})
    mark(item, "started")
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
    cause = if not Runner.wait?(reason), do: String.replace(reason, ~r/\d+/, "#")

    record(root, {run, item}, "delivery_failed", %{
      "reason" => reason,
      "waits" => waits,
      "cause" => cause,
      "identity" => Crashes.identity()
    })

    tries = tries(root, {run, item})

    if waits or length(tries) < @tries do
      if held?(root, {run, item}),
        do: alert(root, run, item, "failed twice on one cause: #{reason}")

      mark(item, "queued")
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

      alert(root, run, item, "was not delivered after #{@tries} tries: #{reason}")
      :reopened
    end
  end

  defp alert(root, run, item, why) do
    Inbox.alert(root, nil, %{
      kind: "alert",
      addressee: "orchestrator",
      change: run.change,
      task: run.task,
      key: "harness:delivery:" <> String.slice(run.id, 0, 8),
      reason:
        "run #{String.slice(run.id, 0, 8)}: the answer #{inspect(item.decision)} by " <>
          "#{item.decided_by} #{why}",
      data: %{"cause" => "delivery"}
    })
  end

  @doc "Whether the decision `rec` holds failed twice on one cause under this code (`coding-loop/FR-10180`)."
  @spec held?(Path.t(), {struct(), struct()}) :: boolean()
  def held?(root, rec) do
    identity = Crashes.identity()

    root
    |> of_decision(rec, ["delivery_failed"])
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(2)
    |> Ash.read!()
    |> case do
      [
        %{data: %{"cause" => c, "identity" => ^identity}},
        %{data: %{"cause" => c, "identity" => ^identity}}
      ]
      when is_binary(c) ->
        true

      _ ->
        false
    end
  end

  @doc """
  Whether the decision `item` holds on `run` is due again at `now`
  (`coding-loop/FR-10180`): the first retry at once, then n counted
  failures wait 60 s * 2^(n-2) after the newest; never while the run is held
  on one cause.
  """
  @spec due?(Path.t(), {struct(), struct()}, DateTime.t()) :: boolean()
  def due?(root, rec, now), do: not held?(root, rec) and due_after(root, rec, now)

  defp due_after(root, {run, item}, now) do
    case tries(root, {run, item}) do
      tries when length(tries) < 2 ->
        true

      tries ->
        DateTime.diff(now, List.last(tries).inserted_at) >= 60 * Integer.pow(2, length(tries) - 2)
    end
  end

  @doc """
  Marks the decided `item` with where its delivery stands under `"delivery"`
  (`coding-loop/FR-553`): `queued` until a unit takes it, then `started`.
  """
  @spec mark(struct(), String.t()) :: :ok
  def mark(item, state) do
    item = Ash.get!(Item, item.id)

    if item.data["delivery"] != state,
      do: Ash.update!(item, %{data: Map.put(item.data, "delivery", state)}, action: :fold)

    :ok
  end

  @doc "The newest delivery event of the decision `item` holds on `run` but `delivery_began`, or `nil`."
  @spec last(Path.t(), {struct(), struct()}) :: struct() | nil
  def last(root, {run, item}),
    do: events(root, {run, item}) |> Enum.reject(&(&1.kind == "delivery_began")) |> List.last()

  @doc "Why the newest delivery of `run` failed, whatever its decision, or `nil`; a wait for a slot is no failure."
  @spec failure(Path.t(), struct()) :: String.t() | nil
  def failure(root, run) do
    Event
    |> Ash.Query.filter(
      repo_root == ^root and task_run_id == ^run.id and
        kind in ["delivery_started", "delivery_failed"]
    )
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [%{kind: "delivery_failed", data: %{"reason" => reason}}] ->
        if not Runner.slot_wait?(reason), do: reason

      _ ->
        nil
    end
  end

  @doc "Whether the newest delivery of the decision `item` holds on `run` began its command."
  @spec began?(Path.t(), {struct(), struct()}) :: boolean()
  def began?(root, {run, item}),
    do: match?(%{kind: "delivery_began"}, List.last(events(root, {run, item})))

  @doc "The owner of the newest delivery started for the decision `item` holds on `run`, or `nil`."
  @spec owner(Path.t(), {struct(), struct()}) :: String.t() | nil
  def owner(root, {run, item}) do
    case for e <- events(root, {run, item}), e.kind == "delivery_started", do: e do
      [] -> nil
      started -> List.last(started).data["owner"]
    end
  end

  @doc """
  Whether the waiting `run` parked again after `item` was decided and after
  the decision's last delivery event (`coding-loop/FR-736`): the decision
  answered an ask the run no longer holds.
  """
  @spec asked_again?(Path.t(), {struct(), struct()}) :: boolean()
  def asked_again?(root, {run, item} = rec) do
    with :waiting <- run.state,
         %{inserted_at: at} <- parked(root, run),
         true <- DateTime.after?(at, item.decided_at) do
      case last(root, rec) do
        nil -> true
        event -> DateTime.after?(at, event.inserted_at)
      end
    else
      _ -> false
    end
  end

  @doc """
  Gives the decision `item` holds back to the person: the item reads the
  run's new ask with no decision (`coding-loop/FR-736`).
  """
  @spec ask_again(Path.t(), {struct(), struct()}) :: :ok
  def ask_again(root, {run, item}) do
    Decide.undecide(root, {:run, run.id})
    Ash.update!(Ash.get!(Item, item.id), %{reason: TaskRun.asked(run)}, action: :revise)

    Logger.info(
      "run #{String.slice(run.id, 0, 8)} asked again after the answer #{inspect(item.decision)} by #{item.decided_by}"
    )

    :ok
  end

  defp parked(root, run) do
    Event
    |> Ash.Query.filter(repo_root == ^root and task_run_id == ^run.id and kind == "parked")
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> List.first()
  end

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

  defp tries(root, rec),
    do: for(e <- events(root, rec), e.kind == "delivery_failed", e.data["waits"] != true, do: e)

  defp events(root, rec),
    do: root |> of_decision(rec, @kinds) |> Ash.Query.sort(seq: :asc) |> Ash.read!()

  defp of_decision(root, {run, item}, kinds) do
    at = DateTime.to_iso8601(item.decided_at)

    Event
    |> Ash.Query.filter(
      repo_root == ^root and task_run_id == ^run.id and kind in ^kinds and
        fragment("?->>'item'", data) == ^item.id and
        fragment("?->>'decided_at'", data) == ^at
    )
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
