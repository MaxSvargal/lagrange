defmodule Lagrange.Loop.LimitHold do
  @moduledoc """
  The hold a refused usage or rate limit puts on an account's coder turns
  (`coding-loop/FR-013`): the target `limit:<account>`, where the account
  is the agent CLI's configuration directory, and its end in `lifts`. A
  turn waits for it before it starts (`Lagrange.Loop.Accounts`), never once
  running. A weekly refusal of one model family (`seven_day_<family>`)
  holds `limit:<account>@<family>`, which stops only turns on that family's
  models (`coding-loop/FR-2168`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.Store.{Hold, Setting}
  @strikes 3

  @prefix "limit:"

  @doc """
  The default account of `config`, the loop's settings: the agent CLI's
  configuration directory `Lagrange.Loop.Config.config_dir/1` names, never
  the process's `CLAUDE_CONFIG_DIR` (`coding-loop/FR-471`).
  """
  @spec account(keyword()) :: String.t()
  def account(config \\ []), do: Lagrange.Loop.Config.config_dir(config)

  @doc "Holds `account`'s turns until `until` for `reason`, set by `by`."
  @spec place(String.t(), DateTime.t(), String.t(), String.t()) :: :ok
  def place(account, %DateTime{} = until, reason, by) do
    Ash.create!(
      Hold,
      %{
        target: @prefix <> account,
        reason: reason,
        by: by,
        lifts: "itself at " <> DateTime.to_iso8601(until)
      },
      action: :place
    )

    :ok
  end

  @doc "The reason of a hold on `account` for not being signed in."
  @spec signed_out(String.t()) :: String.t()
  def signed_out(account), do: "not signed in on #{account}"

  @doc "The reason of a hold on `account` for a host that reached no API (`coding-loop/FR-2135`)."
  @spec no_egress(String.t()) :: String.t()
  def no_egress(account), do: "no egress to the agent's API on #{account}"

  @doc "Whether a standing hold on `account` is for not being signed in."
  @spec signed_out?(String.t()) :: boolean()
  def signed_out?(account) do
    until(account) != nil and
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(target == ^(@prefix <> account) and reason == ^signed_out(account))
      |> Ash.exists?()
  end

  @doc "When `account`'s turns may start again, or `nil` when no hold stands; lifts the ended ones."
  @spec until(String.t()) :: DateTime.t() | nil
  def until(account) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == ^(@prefix <> account))
    |> Ash.read!()
    |> latest()
  end

  @doc """
  When a turn of `model` may start on `account` again: the later of the
  account-wide hold and the hold of the family `model` names, or `nil`;
  `until/1` for a `nil` model (`coding-loop/FR-2168`).
  """
  @spec until(String.t(), String.t() | nil) :: DateTime.t() | nil
  def until(account, nil), do: until(account)

  def until(account, model) do
    family = with {_, at} <- family_hold(account, model), do: at

    [until(account), family]
    |> Enum.reject(&is_nil/1)
    |> Enum.max(DateTime, fn -> nil end)
  end

  @doc "The `{family, until}` of the standing family hold on `account` that stops `model`, or `nil`."
  @spec family_hold(String.t(), String.t()) :: {String.t(), DateTime.t()} | nil
  def family_hold(account, model) do
    families =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(contains(target, ^(@prefix <> account <> "@")))
      |> Ash.read!()
      |> Enum.group_by(&String.replace_prefix(&1.target, @prefix <> account <> "@", ""))

    Enum.find_value(families, fn {family, holds} ->
      if String.contains?(model, family), do: (at = latest(holds)) && {family, at}
    end)
  end

  defp latest(holds) do
    now = DateTime.utc_now()

    holds
    |> Enum.flat_map(fn hold ->
      {:ok, at, _} =
        hold.lifts |> String.replace_prefix("itself at ", "") |> DateTime.from_iso8601()

      if DateTime.compare(at, now) == :gt do
        [at]
      else
        Ash.update!(hold, %{lifted_by: "loop"}, action: :lift)
        []
      end
    end)
    |> Enum.max(DateTime, fn -> nil end)
  end

  @use_prefix "account.limit:"
  @windows %{"seven_day" => "weekly"}

  @doc """
  Keeps `account`'s last reported use of each limit window from the turn
  `events`: the `utilization` and `rateLimitType` of the last
  `rate_limit_event` of each window that carries one, stamped `at`
  (`observability/FR-022`, `coding-loop/FR-2168`).
  """
  @spec observe(String.t(), [map()]) :: :ok
  def observe(account, events) do
    used =
      for %{"type" => "rate_limit_event", "rate_limit_info" => %{"utilization" => u} = info} <-
            events,
          is_number(u),
          do: %{
            "used" => u,
            "window" => Map.get(@windows, info["rateLimitType"], info["rateLimitType"]),
            "resets_at" => info["resetsAt"],
            "at" => DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
          }

    if used != [] do
      kept = Map.merge(Map.get(uses(), account, %{}), Map.new(used, &{&1["window"], &1}))

      Ash.create!(Setting, %{key: @use_prefix <> account, value: JSON.encode!(kept)},
        action: :put
      )
    end

    :ok
  end

  @doc "Each account's last reported use of each limit window, by account and window."
  @spec uses() :: %{String.t() => %{String.t() => map()}}
  def uses do
    for %{key: @use_prefix <> account, value: value} <- Ash.read!(Setting),
        {:ok, %{} = use} <- [JSON.decode(value || "")],
        into: %{},
        do: {account, windows(use)}
  end

  defp windows(%{"window" => window} = reading), do: %{window => reading}
  defp windows(windows), do: windows

  @doc """
  Runs `call` (an agent turn that answers `{account, result}`), and again
  after each limit refusal: holds the refused account until the refusal's
  reset (at once when it is already past, `limit_wait` seconds when none),
  telling `notify` `{:held, account, kind, until, text}` and `{:fault, text}`.
  A refusal with no future reset in a structured event, three in a row,
  returns `{:error, text}` instead of holding again. A `call` of arity 1 is
  given the refused call's `{account, result}` (`nil` on the first call), so the new call
  can resume the refused session (`coding-loop/FR-1885`).
  """
  @spec guard(
          (-> {String.t(), term()}) | (term() -> {String.t(), term()}),
          pos_integer(),
          (term() -> any())
        ) :: term()
  def guard(call, limit_wait, notify, models \\ []),
    do: guard(call, {limit_wait, models}, notify, 0, nil)

  defp guard(call, {limit_wait, models} = limits, notify, strikes, refused) do
    {account, result} = if is_function(call, 1), do: call.(refused), else: call.()

    with {:ok, turn} <- result,
         :ok <- observe(account, turn.events),
         %{} = refusal <- Stream.limit(turn.events) do
      now = DateTime.utc_now()
      reset = refusal.resets_at && DateTime.from_unix!(refusal.resets_at)
      future? = reset != nil and DateTime.compare(reset, now) == :gt
      strikes = if future? and refusal.source == :event, do: 0, else: strikes + 1

      cond do
        strikes >= @strikes ->
          notify.({:fault, refusal.text})
          {:error, "usage limit refusal repeated past its reset: #{refusal.text}"}

        future? ->
          hold(account, refusal, reset, notify, models)
          guard(call, limits, notify, strikes, {account, result})

        is_nil(reset) ->
          hold(account, refusal, DateTime.add(now, limit_wait, :second), notify, models)
          guard(call, limits, notify, strikes, {account, result})

        true ->
          guard(call, limits, notify, strikes, {account, result})
      end
    else
      _ -> result
    end
  end

  # `coding-loop/FR-2168`: a family's weekly refusal holds that family only when an entry runs it.
  defp hold(account, refusal, until, notify, models) do
    family = Map.get(refusal, :family)

    target =
      if family && Enum.any?(models, &(is_binary(&1) and String.contains?(&1, family))),
        do: account <> "@" <> family,
        else: account

    place(target, until, "#{refusal.kind} refused on #{target}", "loop")
    notify.({:held, target, refusal.kind, until, refusal.text})
  end
end
