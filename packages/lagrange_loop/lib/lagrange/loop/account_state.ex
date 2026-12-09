defmodule Lagrange.Loop.AccountState do
  @moduledoc """
  Whether an account of the turn pool can take a turn (`coding-loop/FR-1657`):
  an account directory with no sign-in (the agent CLI's `.claude.json` and
  no `.credentials.json` in it) is told apart from an account whose usage limit
  is spent, which holds until its reset time. The pool schedules no turn on
  either; the health pass raises a distinct alert for each
  (`coding-loop/FR-1658`).
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.Store.{Hold, Setting}

  @prefix "account.state:"
  @credentials ".credentials.json"
  @state ".claude.json"
  @hold "limit:"

  @doc """
  The sign-in of a pool account read from its directory: `:ok`,
  `{:no_sign_in, why}`, or `:unknown` for a directory the CLI never ran in,
  the default account or a profile row that runs the default sign-in
  (no `dir:`), and an account whose turns run as another Unix user,
  whose directory this account cannot read.
  """
  @spec sign_in(map()) :: :ok | {:no_sign_in, String.t()} | :unknown
  def sign_in(%{user: user}) when is_binary(user), do: :unknown
  def sign_in(%{slots: nil}), do: :unknown

  def sign_in(%{dir: dir} = account) do
    cond do
      {"CLAUDE_CONFIG_DIR", false} in Map.get(account, :env, []) ->
        :unknown

      File.exists?(Path.join(dir, @credentials)) ->
        :ok

      File.exists?(Path.join(dir, @state)) ->
        {:no_sign_in,
         "#{dir} holds the agent CLI's #{@state} and no #{@credentials}: it was never signed in"}

      true ->
        :unknown
    end
  end

  @doc """
  The spent usage limit of the account directory `dir`: `{reason, until}` of
  its latest standing limit hold that is not a sign-in hold, or nil.
  """
  @spec quota(String.t()) :: {String.t(), DateTime.t()} | nil
  def quota(dir) do
    now = DateTime.utc_now()

    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(
      target == ^(@hold <> dir) and not contains(reason, "not signed in") and
        not contains(reason, "no egress")
    )
    |> Ash.read!()
    |> Enum.flat_map(fn hold ->
      with "itself at " <> at <- hold.lifts,
           {:ok, until, _} <- DateTime.from_iso8601(at),
           :gt <- DateTime.compare(until, now) do
        [{hold.reason, until}]
      else
        _ -> []
      end
    end)
    |> Enum.max_by(&elem(&1, 1), DateTime, fn -> nil end)
  end

  @doc """
  Keeps the sign-in state of `account` for the health pass: `{:no_sign_in,
  why}` or `:ok`.
  """
  @spec record(map(), :ok | {:no_sign_in, String.t()}) :: :ok
  def record(account, state) do
    value =
      case state do
        {:no_sign_in, why} -> %{"state" => "no_sign_in", "why" => why}
        :ok -> %{"state" => "ok"}
      end

    value =
      Map.merge(value, %{
        "name" => account.name,
        "dir" => account.dir,
        "login" => account[:login],
        "at" => DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      })

    Ash.create!(Setting, %{key: @prefix <> account.dir, value: JSON.encode!(value)}, action: :put)
    :ok
  end

  @doc "Clears a kept no-sign-in state of `account` once it took a turn."
  @spec clear(map()) :: :ok
  def clear(account) do
    kept =
      Setting
      |> Ash.Query.filter(key == ^(@prefix <> account.dir))
      |> Ash.read!()

    if Enum.any?(kept, &String.contains?(&1.value || "", "\"no_sign_in\"")),
      do: record(account, :ok),
      else: :ok
  end

  @doc """
  Lifts the standing limit holds and deletes the kept sign-in states of every
  account directory `dirs` does not name, as a profile row that moved to
  another directory leaves them (`coding-loop/FR-1892`); logs each dropped
  one once and answers the dropped directories.
  """
  @spec forget_unnamed([String.t()]) :: [String.t()]
  def forget_unnamed(dirs) do
    holds =
      for %{target: @hold <> target} = hold <- Ash.read!(Ash.Query.for_read(Hold, :active)),
          dir = target |> String.split("@", parts: 2) |> hd(),
          dir not in dirs do
        Ash.update!(hold, %{lifted_by: "loop"}, action: :lift)
        Logger.warning("lifted the hold #{inspect(hold.reason)} on #{dir}: no account names it")
        dir
      end

    states =
      for %{key: @prefix <> dir} = setting <- Ash.read!(Setting), dir not in dirs do
        Ash.destroy!(setting, action: :destroy)
        Logger.warning("dropped the kept sign-in state of #{dir}: no account names it")
        dir
      end

    Enum.uniq(holds ++ states)
  end

  @doc "The accounts kept as having no sign-in, each a map of `name`, `dir`, `login`, `why`, `at`."
  @spec unsigned() :: [map()]
  def unsigned do
    for %{key: @prefix <> _, value: value} <- Ash.read!(Setting),
        {:ok, %{"state" => "no_sign_in"} = state} <- [JSON.decode(value || "")],
        do: state
  end

  @doc "The account directories whose usage limit is spent, each `{dir, reason, until}`."
  @spec spent() :: [{String.t(), String.t(), DateTime.t()}]
  def spent do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.read!()
    |> Enum.flat_map(fn
      %{target: @hold <> dir} -> if String.contains?(dir, "@"), do: [], else: [dir]
      _ -> []
    end)
    |> Enum.uniq()
    |> Enum.flat_map(fn dir ->
      case quota(dir) do
        {reason, until} -> [{dir, reason, until}]
        nil -> []
      end
    end)
  end
end
