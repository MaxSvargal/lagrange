defmodule Lagrange.Loop.Spend do
  @moduledoc """
  The change breaker (`coding-loop/FR-282`): a change whose `turn` events
  spent more than `change_spend` times `session_tokens` input, cache-creation
  and output tokens since its last `closed`, `landed` or `plan_landed`
  event and the last lift of its hold gets the hold `change:<id>` and one
  alert. `mix lagrange.loop resume --change NAME` lifts it.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Hold}

  @ends ["closed", "landed", "plan_landed"]

  @doc """
  The reason by change of `changes` held in `root`: an active `change:`
  hold, or the one this call places on a change over its spend.
  """
  @spec held(Path.t(), [String.t()], keyword()) :: %{String.t() => String.t()}
  def held(_root, [], _config), do: %{}

  def held(root, changes, config) do
    holds = holds(root)
    cap = cap(config)
    open = Enum.reject(changes, &Map.has_key?(holds, &1))
    spent = if cap && open != [], do: spent(root, open), else: %{}

    for {change, n} <- spent,
        n > cap,
        into: Map.take(holds, changes),
        do: {change, place(root, change, config, n, cap)}
  end

  @doc "The reason `change` is held, as `held/3`; `nil` when it is not."
  @spec check(Path.t(), String.t(), keyword()) :: String.t() | nil
  def check(root, change, config), do: Map.get(held(root, [change], config), change)

  @doc "Lifts the holds of `change` in `root` for `by`; `{:ok, holds lifted}`."
  @spec resume(Path.t(), String.t(), String.t()) :: {:ok, non_neg_integer()}
  def resume(root, change, by) do
    lifted =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(target == ^"change:#{change}" and repo_root == ^root)
      |> Ash.read!()
      |> Enum.map(&Ash.update!(&1, %{lifted_by: by}, action: :lift))

    {:ok, length(lifted)}
  end

  defp holds(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(repo_root == ^root and like(target, "change:%"))
    |> Ash.read!()
    |> Map.new(fn %{target: "change:" <> change, reason: reason} -> {change, reason} end)
  end

  defp cap(config) do
    if n = config[:change_spend], do: round(n * config[:session_tokens])
  end

  defp spent(root, changes) do
    lifts = lifts(root, changes)

    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(change in ^changes and kind in ^["turn" | @ends])
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!()
    |> Enum.group_by(& &1.change)
    |> Map.new(fn {change, events} -> {change, tail(events, lifts[change])} end)
  end

  defp tail(events, lifted) do
    events
    |> Enum.reject(&(lifted && DateTime.compare(&1.inserted_at, lifted) != :gt))
    |> Enum.reverse()
    |> Enum.take_while(&(&1.kind == "turn"))
    |> Enum.map(fn e ->
      Enum.sum(for k <- ~w(input cache_creation output), do: e.data[k] || 0)
    end)
    |> Enum.sum()
  end

  defp lifts(root, changes) do
    targets = Enum.map(changes, &"change:#{&1}")

    Hold
    |> Ash.Query.filter(repo_root == ^root and target in ^targets and not is_nil(lifted_at))
    |> Ash.read!()
    |> Enum.group_by(fn %{target: "change:" <> c} -> c end, & &1.lifted_at)
    |> Map.new(fn {c, ats} -> {c, Enum.max(ats, DateTime)} end)
  end

  defp place(root, change, config, spent, cap) do
    reason =
      "held: change #{change} spent #{spent} tokens in turns since its last closed task, " <>
        "over change_spend #{config[:change_spend]} times session_tokens = #{cap}; " <>
        "lift it with mix lagrange.loop resume --change #{change}"

    Ash.create!(
      Hold,
      %{
        repo_root: root,
        target: "change:#{change}",
        reason: reason,
        by: "loop",
        lifts: "resume --change #{change}"
      },
      action: :place
    )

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
end
