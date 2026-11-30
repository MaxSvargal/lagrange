defmodule Lagrange.Loop.LaunchWindow do
  @moduledoc """
  The launch gate of an account's 5-hour window (`coding-loop/FR-1876`,
  `coding-loop/FR-1877`, `coding-loop/FR-1878`). Before a turn or a lane
  starts on an account, `decide/4` compares the window's remaining tokens
  with the launch's expected cost and answers `{:launch, model, record}`,
  `{:defer, reset, reason}` or, for `on_short: :refuse`, `{:refuse, reason}`.
  A window that cannot be read never defers; a running turn is never cut.
  A deferred launch is kept (`defer/4`) until its window's reset, and the
  health pass raises one alert per account and window (`findings/1`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.LimitHold
  alias Lagrange.Loop.Store.Setting

  @window_s 5 * 3600
  @default_size 1_000_000
  @sonnet_ratio 0.2
  @mechanical [:draft, :merge_main, :id, :doc]
  @prefix "launch.deferred:"
  @history 10

  @typedoc "A launch brief: `:tokens` (`session_tokens`), the briefed `:model` and the task `:kind`."
  @type brief :: %{optional(:tokens) => pos_integer() | nil, model: String.t(), kind: atom()}

  @doc """
  The account's 5-hour window at `now`: `{:ok, %{used: tokens, resets_at: dt}}`
  or `:unknown`. The use row of `LimitHold.uses/0` counts while its reset is
  ahead; the usage records of the account's turns (`opts[:turns]`, each
  `%{at: dt, tokens: n}`) since the window's start are summed as a lower
  bound. Options: `:uses`, `:turns`, `:window_size`.
  """
  @spec remaining(String.t(), DateTime.t(), keyword()) ::
          {:ok, %{used: non_neg_integer(), resets_at: DateTime.t()}} | :unknown
  def remaining(account, now, opts \\ []) do
    uses = Keyword.get_lazy(opts, :uses, &LimitHold.uses/0)
    size = window_size(opts)
    row = fresh_row(uses[account], now)
    recent = recent_turns(Keyword.get(opts, :turns, []), now)

    case {row, recent} do
      {nil, []} ->
        :unknown

      {nil, turns} ->
        first = turns |> Enum.map(& &1.at) |> Enum.min(DateTime)
        {:ok, %{used: sum(turns), resets_at: DateTime.add(first, @window_s)}}

      {{fraction, reset}, turns} ->
        start = DateTime.add(reset, -@window_s)
        in_window = Enum.filter(turns, &(DateTime.compare(&1.at, start) != :lt))
        {:ok, %{used: max(round(fraction * size), sum(in_window)), resets_at: reset}}
    end
  end

  @doc "Whether a launch of `cost` tokens fits a window of `size` with `used` spent."
  @spec fits?(number(), number(), number()) :: boolean()
  def fits?(used, cost, size), do: used + cost <= size

  @doc """
  The expected token cost of a launch: the brief's `:tokens`, else the median
  of the last 10 of `opts[:history]` (the account's launches of the same kind),
  else `nil`.
  """
  @spec cost(map(), keyword()) :: non_neg_integer() | nil
  def cost(%{tokens: tokens}, _opts) when is_integer(tokens), do: tokens

  def cost(_brief, opts) do
    case opts |> Keyword.get(:history, []) |> Enum.take(-@history) |> Enum.sort() do
      [] ->
        nil

      sorted ->
        n = length(sorted)

        if rem(n, 2) == 1,
          do: Enum.at(sorted, div(n, 2)),
          else: div(Enum.at(sorted, div(n, 2) - 1) + Enum.at(sorted, div(n, 2)), 2)
    end
  end

  @doc "Whether `kind` is mechanical work (draft, merge, id or doc) that sonnet may take."
  @spec mechanical?(atom()) :: boolean()
  def mechanical?(kind), do: kind in @mechanical

  @doc """
  Decides the launch of `brief` on `account` at `now`. The briefed model when
  it fits; else sonnet for a mechanical task whose scaled cost fits; else
  `{:defer, reset, reason}` (`{:refuse, reason}` with `on_short: :refuse`).
  An unreadable window or an unknown cost launches the briefed model.
  """
  @spec decide(String.t(), brief(), DateTime.t(), keyword()) ::
          {:launch, String.t(), map()}
          | {:defer, DateTime.t(), String.t()}
          | {:refuse, String.t()}
  def decide(account, brief, now, opts \\ []) do
    size = window_size(opts)

    with {:ok, %{used: used, resets_at: reset}} <- remaining(account, now, opts),
         cost when is_integer(cost) <- cost(brief, opts) do
      sonnet = round(cost * Keyword.get(opts, :sonnet_ratio, @sonnet_ratio))

      cond do
        fits?(used, cost, size) ->
          launched(brief, brief.model)

        brief.model != "sonnet" and mechanical?(brief.kind) and fits?(used, sonnet, size) ->
          launched(brief, "sonnet")

        true ->
          reason =
            "the 5-hour window of #{account} holds #{max(size - used, 0)} tokens, " <>
              "the launch needs #{cost}; it resets at #{iso(reset)}"

          if opts[:on_short] == :refuse, do: {:refuse, reason}, else: {:defer, reset, reason}
      end
    else
      _ -> launched(brief, brief.model)
    end
  end

  defp launched(brief, model),
    do: {:launch, model, %{model: model, briefed: brief.model, kind: brief.kind}}

  @doc "Keeps launch `id` deferred on `account` until `reset` (the window's end) for `reason`."
  @spec defer(String.t(), String.t(), DateTime.t(), String.t(), DateTime.t()) :: :ok
  def defer(account, id, %DateTime{} = reset, reason, now \\ DateTime.utc_now()) do
    purge(now)
    key = "#{@prefix}#{account}:#{iso(reset)}:#{id}"

    value =
      JSON.encode!(%{"account" => account, "reset" => iso(reset), "id" => id, "reason" => reason})

    Ash.create!(Setting, %{key: key, value: value}, action: :put)
    :ok
  end

  @doc "The deferred launches whose window has not reset at `now`: `%{account, reset, id, reason}`."
  @spec deferred(DateTime.t()) :: [map()]
  def deferred(now) do
    for %{key: @prefix <> _, value: value} <- Ash.read!(Setting),
        {:ok, %{"reset" => at} = row} <- [JSON.decode(value || "")],
        {:ok, reset, _} <- [DateTime.from_iso8601(at)],
        DateTime.compare(reset, now) == :gt,
        do: %{account: row["account"], reset: reset, id: row["id"], reason: row["reason"]}
  end

  @doc """
  The health pass findings (`coding-loop/FR-1878`): one per account and window
  with a launch deferred in it, keyed by the account and the reset.
  """
  @spec findings(DateTime.t()) :: [map()]
  def findings(now) do
    now
    |> deferred()
    |> Enum.group_by(&{&1.account, &1.reset})
    |> Enum.sort()
    |> Enum.map(fn {{account, reset}, rows} ->
      n = length(rows)

      %{
        key: "launch:deferred:#{account}:#{iso(reset)}",
        cause:
          "#{n} launches are deferred on #{account} until its 5-hour window resets at #{iso(reset)}",
        evidence: "loop database settings rows #{@prefix}#{account}:#{iso(reset)}:*",
        act: "nothing before #{iso(reset)}; add an account to the pool if the wait is too long"
      }
    end)
  end

  defp purge(now) do
    for %{key: @prefix <> _ = key, value: value} = row <- Ash.read!(Setting),
        {:ok, %{"reset" => at}} <- [JSON.decode(value || "")],
        {:ok, reset, _} <- [DateTime.from_iso8601(at)],
        DateTime.compare(reset, now) != :gt,
        key != "",
        do: Ash.destroy!(row)

    :ok
  end

  defp fresh_row(%{"window" => "five_hour", "used" => u, "resets_at" => at}, now)
       when is_number(u) and is_integer(at) do
    reset = DateTime.from_unix!(at)
    if DateTime.compare(reset, now) == :gt, do: {u, reset}
  end

  defp fresh_row(_row, _now), do: nil

  defp recent_turns(turns, now) do
    since = DateTime.add(now, -@window_s)
    Enum.filter(turns, &(DateTime.compare(&1.at, since) != :lt))
  end

  defp sum(turns), do: turns |> Enum.map(& &1.tokens) |> Enum.sum()

  defp window_size(opts),
    do: opts[:window_size] || Application.get_env(:lagrange_loop, :window_size, @default_size)

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
