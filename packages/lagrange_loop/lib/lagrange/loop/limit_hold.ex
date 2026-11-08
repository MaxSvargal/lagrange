defmodule Lagrange.Loop.LimitHold do
  @moduledoc """
  The hold a refused usage or rate limit puts on an account's coder turns
  (`coding-loop/FR-013`): the target `limit:<account>`, where the account
  is the agent CLI's configuration directory, and its end in `lifts`. A
  turn waits for it before it starts, never once running.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Hold

  @prefix "limit:"

  @doc "The account of this process: the agent CLI's configuration directory."
  @spec account() :: String.t()
  def account,
    do: Lagrange.Env.get("CLAUDE_CONFIG_DIR") || Path.join(System.user_home!(), ".claude")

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

  @doc "When `account`'s turns may start again, or `nil` when no hold stands; lifts the ended ones."
  @spec until(String.t()) :: DateTime.t() | nil
  def until(account) do
    now = DateTime.utc_now()

    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == ^(@prefix <> account))
    |> Ash.read!()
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

  @doc "Blocks until `account` has no hold; calls `waiting` with the end once, when it has to wait."
  @spec wait(String.t(), (DateTime.t() -> any())) :: :ok
  def wait(account, waiting), do: wait(account, waiting, false)

  defp wait(account, waiting, waited?) do
    case until(account) do
      nil ->
        :ok

      at ->
        unless waited?, do: waiting.(at)
        Process.sleep(max(1, min(DateTime.diff(at, DateTime.utc_now(), :millisecond), 1_000)))
        wait(account, waiting, true)
    end
  end
end
