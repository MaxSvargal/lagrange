defmodule Lagrange.Platform.Test.HistoryAuthority do
  @moduledoc """
  A `Lagrange.Accounts.Authority` that keeps each person's password hashes
  from `password_set/2` and refuses any of their last three through
  `judge_password/3` (`accounts/FR-069`), and the product that names it.
  `fail_sets/1` makes `password_set/2` answer `{:error, :unavailable}` for
  one person.
  """
  @behaviour Lagrange.Accounts.Authority

  @table __MODULE__

  @doc "Creates the history table once for the whole run."
  def start do
    case Agent.start(&make_table/0, name: __MODULE__.Owner) do
      {:ok, _owner} -> :ok
      {:error, {:already_started, _owner}} -> :ok
    end
  end

  defp make_table,
    do: :ets.new(@table, [:named_table, :public, :bag, read_concurrency: true])

  def fail_sets(user), do: :ets.insert(@table, {{:fail, user.id}, true})

  def history(user),
    do: for({_, hash} <- :ets.lookup(@table, {:hash, user.id}), do: hash)

  @impl true
  def allow?(_actor, _organization, _action, _target), do: true

  @impl true
  def granted(_membership, _via, _changeset), do: :ok

  @impl true
  def judge_password(nil, _password, _organization), do: :ok

  def judge_password(user, password, _organization) do
    if user |> history() |> Enum.take(-3) |> Enum.any?(&Bcrypt.verify_pass(password, &1)),
      do: {:error, "was used recently, choose another"},
      else: :ok
  end

  @impl true
  def password_set(user, _via) do
    case :ets.lookup(@table, {:fail, user.id}) do
      [] ->
        :ets.insert(@table, {{:hash, user.id}, user.hashed_password})
        :ok

      _failing ->
        {:error, :unavailable}
    end
  end
end

defmodule Lagrange.Platform.Test.HistoryAuthorityProduct do
  @moduledoc "A product naming `Lagrange.Platform.Test.HistoryAuthority` (`accounts/FR-069`)."
  use Lagrange.Product

  identity do
    name("Fixture")
    currency(:usd)
    authority(Lagrange.Platform.Test.HistoryAuthority)
  end
end
