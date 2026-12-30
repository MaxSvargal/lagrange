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
  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Setting}

  @window_s 5 * 3600
  @mechanical [:gate, :mechanical]
  @prefix "launch.deferred:"
  @history 10

  @typedoc "A launch brief: `:tokens` (`session_tokens`), the briefed `:model` and the task `:kind`."
  @type brief :: %{optional(:tokens) => pos_integer() | nil, model: String.t(), kind: atom()}

  @doc """
  The account's 5-hour window at `now`: `{:ok, %{used: tokens, resets_at: dt}}`
  or `:unknown`. The use row of `LimitHold.uses/0` counts while its reset is
  ahead; the usage records of the account's turns (`opts[:turns]`, each
  `%{at: dt, tokens: n}`) since the window's start are summed as a lower
  bound. Options (each read from the loop's records when absent): `:uses`,
  `:turns`, `:window_size`.
  """
  @spec remaining(String.t(), DateTime.t(), keyword()) ::
          {:ok, %{used: non_neg_integer(), resets_at: DateTime.t()}} | :unknown
  def remaining(account, now, opts \\ []) do
    opts = fill(account, now, opts)
    uses = opts[:uses]
    size = opts[:window_size] || 0
    row = fresh_row(uses[account], now)
    recent = recent_turns(opts[:turns], now)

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

  @kinds %{"gate" => :gate, "mechanical" => :mechanical}

  @doc """
  The kind of a task: its `{tier: ...}` marker, `gate` or `mechanical`, names
  mechanical work (`coding-loop/FR-2157`); any other task is `:code`.
  """
  @spec kind(map()) :: atom()
  def kind(%{markers: %{"tier" => tier}}), do: Map.get(@kinds, tier, :code)
  def kind(_task), do: :code

  @doc "Whether `kind` is mechanical work (a `gate` or `mechanical` task) that sonnet may take."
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
    opts = account |> fill(now, opts) |> history(brief)
    size = opts[:window_size]

    with true <- is_number(size),
         {:ok, %{used: used, resets_at: reset}} <- remaining(account, now, opts),
         cost when is_integer(cost) <- cost(brief, opts) do
      ratio = opts[:sonnet_ratio]

      cond do
        fits?(used, cost, size) ->
          launched(brief, brief.model)

        rank(brief.model) > rank("sonnet") and mechanical?(brief.kind) and
          is_number(ratio) and fits?(used, round(cost * ratio), size) ->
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

  # The short-window fallback never moves a task to a dearer model than its own.
  defp rank(model) do
    cond do
      String.contains?(model, "opus") -> 2
      String.contains?(model, "sonnet") -> 1
      true -> 0
    end
  end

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

  @doc "Forgets the deferrals of launch `id`: it started."
  @spec clear(String.t()) :: :ok
  def clear(id) do
    for %{key: @prefix <> _ = key} = row <- Ash.read!(Setting),
        String.ends_with?(key, ":" <> id),
        do: Ash.destroy!(row)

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

  defp fresh_row(%{"five_hour" => row}, now), do: fresh_row(row, now)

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

  # The production readers behind each option a caller may inject.
  defp fill(account, now, opts) do
    opts
    |> Keyword.put_new_lazy(:uses, &LimitHold.uses/0)
    |> Keyword.put_new_lazy(:turns, fn -> turns(account, now) end)
    |> Keyword.put_new_lazy(:window_size, fn -> window_size(account) end)
    |> Keyword.put_new_lazy(:sonnet_ratio, fn -> setting("launch.sonnet_ratio") end)
  end

  defp history(opts, %{tokens: tokens}) when is_integer(tokens), do: opts

  defp history(opts, brief),
    do: Keyword.put_new_lazy(opts, :history, fn -> history(brief.kind) end)

  @doc "The usage records (`turn` events) of `account`'s turns in the 5 hours before `now`, oldest first."
  @spec turns(String.t(), DateTime.t()) :: [%{at: DateTime.t(), tokens: non_neg_integer()}]
  def turns(account, now) do
    since = DateTime.add(now, -@window_s)

    Event
    |> Ash.Query.filter(
      kind == "turn" and inserted_at >= ^since and fragment("?->>'account'", data) == ^account
    )
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!()
    |> Enum.map(&%{at: &1.inserted_at, tokens: weighted(&1)})
  end

  @doc "The weighted tokens of the last 10 recorded turns of tasks of `kind`, oldest first."
  @spec history(atom()) :: [non_neg_integer()]
  def history(kind) do
    Event
    |> Ash.Query.filter(kind == "turn" and fragment("?->>'task_kind'", data) == ^to_string(kind))
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(@history)
    |> Ash.read!()
    |> Enum.reverse()
    |> Enum.map(&weighted/1)
  end

  @doc "The 5-hour window size of `account` in weighted tokens (setting `launch.window_size:ACCOUNT`), or `nil`."
  @spec window_size(String.t()) :: pos_integer() | nil
  def window_size(account), do: setting("launch.window_size:" <> account)

  defp weighted(event), do: event.data["weighted"] || 0

  # A per-account number the operator sets (design D2, D4); nil when unset.
  defp setting(key) do
    with %{value: value} when is_binary(value) <-
           Setting |> Ash.Query.filter(key == ^key) |> Ash.read_one!(),
         {number, ""} <- Float.parse(value) do
      if String.contains?(value, "."), do: number, else: trunc(number)
    else
      _ -> nil
    end
  end

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
