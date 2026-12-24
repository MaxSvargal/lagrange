defmodule Lagrange.Loop.Spend do
  @moduledoc """
  The change breaker (`coding-loop/FR-282`): a change whose `turn` events
  weighed more than `change_spend` times `session_tokens` weighted tokens
  (`coding-loop/FR-453`) since its last `closed`, `landed` or `plan_landed`
  event and the last lift of its hold gets the hold `change:<id>` and one
  alert. Three or more runs of a change waiting on the same ask, ids and
  numbers aside, place the same hold and one alert (`coding-loop/FR-286`);
  the watch lifts it once fewer than 3 still wait (`coding-loop/FR-717`), and
  places it again when another run parks after a person's lift (`coding-loop/FR-297`).
  `mix lagrange.loop resume --change NAME` lifts either.
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.{Inbox, Settle, Weights}
  alias Lagrange.Loop.Store.{Event, Hold, Item, TaskRun}

  @ends ["closed", "landed", "plan_landed"]
  @same_ask ~r/ wait on the same ask \([^)]*\): (.*); answer one, then lift it with /s
  @until ~r/until (\d{4}-\d\d-\d\dT\d\d:\d\d(?::\d\d(?:\.\d+)?)?)Z/

  @doc """
  The reason by change of `changes` held in `root`: an active `change:`
  hold whose id is not in `passed`, or the one this call places on a change
  over its spend.
  """
  @spec held(Path.t(), [String.t()], keyword(), [String.t()]) :: %{String.t() => String.t()}
  def held(root, changes, config, passed \\ [])
  def held(_root, [], _config, _passed), do: %{}

  def held(root, changes, config, passed) do
    holds = holds(root, passed)
    cap = cap(config)
    open = Enum.reject(changes, &Map.has_key?(holds, &1))
    spent = if cap && open != [], do: spent(root, open, config), else: %{}

    for {change, {n, raw}} <- spent,
        n > cap,
        into: Map.take(holds, changes),
        do: {change, place(root, change, config, {n, raw}, cap)}
  end

  @doc """
  Alerts once on each group of 3 or more waiting runs of one change in
  `root` whose asks match with ids and numbers aside, and holds the change.
  """
  @spec same_ask(Path.t(), keyword()) :: :ok
  def same_ask(root, config) do
    TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(state == :waiting and not is_nil(ask))
    |> Ash.read!()
    |> Enum.group_by(&{&1.change, shape(&1.ask)})
    |> Enum.filter(fn {_, runs} -> length(runs) >= 3 end)
    |> Enum.each(fn {{change, shape}, runs} -> same(root, config, change, shape, runs) end)
  end

  @doc """
  Lifts with `lifted_by: watch` each active same-ask hold of `root` whose
  change has fewer than 3 runs still waiting on one ask shape, closes its
  `same_ask` items and records one `hold_lifted` event with the counts
  read (`coding-loop/FR-717`). A run waits while it is `waiting` on an ask
  no item decided. The holds lifted.
  """
  @spec lift_same_ask(Path.t()) :: [struct()]
  def lift_same_ask(root) do
    holds =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(
        repo_root == ^root and like(target, "change:%") and by == "loop" and
          contains(reason, "wait on the same ask")
      )
      |> Ash.read!()

    if holds == [], do: [], else: lift_same_ask(root, holds)
  end

  defp lift_same_ask(root, holds) do
    decided =
      Item
      |> Ash.Query.filter(repo_root == ^root and like(target, "ask:%") and not is_nil(decision))
      |> Ash.read!()
      |> Enum.map(fn %{target: "ask:" <> run} -> run end)

    waiting =
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(state == :waiting and not is_nil(ask) and id not in ^decided)
      |> Ash.read!()
      |> Enum.group_by(& &1.change, &shape(&1.ask))

    for %{target: "change:" <> change} = hold <- holds,
        counts = Enum.frequencies(Map.get(waiting, change, [])),
        Enum.all?(counts, fn {_, n} -> n < 3 end) do
      lifted = Ash.update!(hold, %{lifted_by: "watch"}, action: :lift)
      Inbox.close(root, "same-ask:#{change}:")
      most = counts |> Map.values() |> Enum.max(fn -> 0 end)

      Ash.create!(
        Event,
        %{
          repo_root: root,
          change: change,
          kind: "hold_lifted",
          data: %{
            "hold" => hold.target,
            "lifted_by" => "watch",
            "rule" => "same_ask",
            "waiting" => most,
            "reason" => "#{most} runs of #{change} still wait on one ask, fewer than 3"
          }
        },
        action: :record
      )

      lifted
    end
  end

  @doc """
  The shape of `text`: uuids and hex shas become `ID` and other digit runs
  `N`, so two texts that differ only in ids and counts share one shape.
  """
  @spec shape(String.t()) :: String.t()
  def shape(text) do
    text
    |> String.replace(~r/\b[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\b/, "ID")
    |> String.replace(~r/\b(?=[0-9a-f]*[0-9])[0-9a-f]{7,40}\b/, "ID")
    |> String.replace(~r/\d+/, "N")
  end

  defp same(root, config, change, shape, runs) do
    ids = Enum.map_join(runs, ", ", &String.slice(&1.id, 0, 8))

    reason =
      "held: #{length(runs)} runs of change #{change} wait on the same ask (#{ids}): " <>
        "#{hd(runs).ask}; answer one: the watch lifts the hold once fewer than 3 runs wait on it"

    alert =
      Inbox.alert(root, config, %{
        kind: "same_ask",
        addressee: "orchestrator",
        change: change,
        reason: reason,
        evidence: "mix lagrange.loop status",
        key: "same-ask:#{change}:#{:erlang.phash2(shape)}"
      })

    until =
      runs
      |> Enum.map(&window(&1.ask))
      |> Enum.reject(&is_nil/1)
      |> Enum.max(DateTime, fn -> nil end)

    renewed? = until != nil and DateTime.after?(until, DateTime.utc_now())

    if not Map.has_key?(holds(root), change) and
         (alert == :new or renewed? or again?(root, change, runs)),
       do: hold(root, change, reason, until)
  end

  # `coding-loop/FR-297`: one of `runs` parked after a person lifted the change's same-ask hold.
  defp again?(root, change, runs) do
    ids = Enum.map(runs, & &1.id)

    Hold
    |> Ash.Query.filter(
      repo_root == ^root and target == ^"change:#{change}" and by == "loop" and
        not is_nil(lifted_at) and contains(reason, "wait on the same ask")
    )
    |> Ash.Query.sort(lifted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> case do
      %{lifted_by: by, lifted_at: at} when by not in ["watch", "window"] ->
        Event
        |> Ash.Query.filter(kind == "parked" and task_run_id in ^ids and inserted_at > ^at)
        |> Ash.exists?()

      _ ->
        false
    end
  end

  @doc """
  Lifts each same-ask hold of `root` whose ask is a usage-limit refusal
  once the window it names has passed at `now` (`coding-loop/FR-2259`): a
  `lifted` event and a log line record it, the runs are retried once, and
  only a refusal naming a later window holds the change again. The holds lifted.
  """
  @spec lapse(Path.t(), DateTime.t()) :: [struct()]
  def lapse(root, now) do
    for hold <-
          Hold
          |> Ash.Query.for_read(:active)
          |> Ash.Query.filter(repo_root == ^root and like(target, "change:%") and by == "loop")
          |> Ash.read!(),
        [_, ask] <- [Regex.run(@same_ask, hold.reason)],
        until = hold.until || window(ask),
        until != nil and DateTime.compare(now, until) != :lt do
      "change:" <> change = hold.target
      at = until |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      hold = Ash.update!(hold, %{lifted_by: "window"}, action: :lift)

      Ash.create!(
        Event,
        %{
          repo_root: root,
          change: change,
          kind: "lifted",
          data: %{"hold" => hold.target, "until" => at, "ask" => ask}
        },
        action: :record
      )

      Logger.info("lifted the same-ask hold of #{change}: its usage-limit window ended at #{at}")
      hold
    end
  end

  # The end of the usage-limit window an ask names, `until TIME`.
  defp window(ask) do
    with true <- Settle.limited?(ask),
         [_, at] <- Regex.run(@until, ask),
         at = if(String.length(at) == 16, do: at <> ":00", else: at),
         {:ok, time, _} <- DateTime.from_iso8601(at <> "Z") do
      time
    else
      _ -> nil
    end
  end

  @doc """
  The reason `change` is held, as `held/4`, past the holds whose ids are in
  `passed`; `nil` when it is not.
  """
  @spec check(Path.t(), String.t(), keyword(), [String.t()]) :: String.t() | nil
  def check(root, change, config, passed \\ []),
    do: Map.get(held(root, [change], config, passed), change)

  @doc """
  Lifts the database holds of `change` in `root` for `by`, never the mirror
  of a file hold (`coding-loop/FR-428`); `{:ok, holds lifted}`.
  """
  @spec resume(Path.t(), String.t(), String.t()) :: {:ok, non_neg_integer()}
  def resume(root, change, by) do
    lifted =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(target == ^"change:#{change}" and repo_root == ^root and by != "file")
      |> Ash.read!()
      |> Enum.map(&Ash.update!(&1, %{lifted_by: by}, action: :lift))

    {:ok, length(lifted)}
  end

  defp holds(root, passed \\ []) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(repo_root == ^root and like(target, "change:%"))
    |> past(passed)
    |> Ash.read!()
    |> Map.new(fn %{target: "change:" <> change, reason: reason} -> {change, reason} end)
  end

  defp past(query, []), do: query
  defp past(query, passed), do: Ash.Query.filter(query, id not in ^passed)

  defp cap(config) do
    if n = config[:change_spend], do: round(n * config[:session_tokens])
  end

  defp spent(root, changes, config) do
    weights = Weights.from(config)
    lifts = lifts(root, changes)

    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(change in ^changes and kind in ^["turn" | @ends])
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!()
    |> Enum.group_by(& &1.change)
    |> Map.new(fn {change, events} -> {change, tail(events, lifts[change], weights)} end)
  end

  # The weighted and the raw tokens of the turns since the last end (`coding-loop/FR-1649`).
  defp tail(events, lifted, weights) do
    turns =
      events
      |> Enum.reject(&(lifted && DateTime.compare(&1.inserted_at, lifted) != :gt))
      |> Enum.reverse()
      |> Enum.take_while(&(&1.kind == "turn"))

    {turns |> Enum.map(&(&1.data["weighted"] || Weights.weigh(&1.data, weights))) |> Enum.sum(),
     turns |> Enum.map(&Weights.weigh(&1.data, Weights.raw())) |> Enum.sum()}
  end

  defp lifts(root, changes) do
    targets = Enum.map(changes, &"change:#{&1}")

    Hold
    |> Ash.Query.filter(repo_root == ^root and target in ^targets and not is_nil(lifted_at))
    |> Ash.read!()
    |> Enum.group_by(fn %{target: "change:" <> c} -> c end, & &1.lifted_at)
    |> Map.new(fn {c, ats} -> {c, Enum.max(ats, DateTime)} end)
  end

  defp place(root, change, config, {spent, raw}, cap) do
    reason =
      "held: change #{change} spent #{spent} tokens weighted by price (#{raw} raw) in turns since its last closed task, " <>
        "over change_spend #{config[:change_spend]} times session_tokens = #{cap}; " <>
        "lift it with mix lagrange.loop resume --change #{change}"

    hold(root, change, reason)

    Inbox.alert(root, config, %{
      kind: "spend",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "mix lagrange.loop log",
      key: "spend:#{change}"
    })

    reason
  end

  defp hold(root, change, reason, until \\ nil) do
    Ash.create!(
      Hold,
      %{
        repo_root: root,
        target: "change:#{change}",
        reason: reason,
        by: "loop",
        lifts: "resume --change #{change}",
        until: until
      },
      action: :place
    )
  end
end
