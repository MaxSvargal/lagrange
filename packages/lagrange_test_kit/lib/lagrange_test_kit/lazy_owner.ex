defmodule LagrangeTestKit.LazyOwner do
  @moduledoc """
  A sandbox owner that holds no connection until the first query reaches it
  (`testing/FR-061`). It shares or allows like `Ecto.Adapters.SQL.Sandbox.start_owner!/2`.
  """
  @moduledoc tier: :internal

  alias DBConnection.Ownership.Manager
  alias Ecto.Adapters.SQL.Sandbox

  @doc "Starts the owner; `shared: true` puts the repo in shared mode on it, else it allows the caller."
  @spec start!(Ecto.Repo.t(), keyword()) :: pid()
  def start!(repo, opts \\ []) do
    parent = self()

    {:ok, pid} =
      Agent.start(fn ->
        %{pid: pool, opts: pool_opts} = Ecto.Adapter.lookup_meta(repo.get_dynamic_repo())
        hooks = [post_checkout: &post_checkout/2, pre_checkin: &pre_checkin/3]
        {:ok, _proxy} = Manager.checkout(pool, hooks ++ pool_opts)

        if opts[:shared],
          do: :ok = Sandbox.mode(repo, {:shared, self()}),
          else: :ok = Sandbox.allow(repo, self(), parent)
      end)

    pid
  end

  defp post_checkout(conn_mod, conn_state) do
    case conn_mod.handle_begin([mode: :transaction], conn_state) do
      {:ok, _, conn_state} ->
        {:ok, Sandbox.Connection, {conn_mod, conn_state, false}}

      {:transaction, _conn_state} ->
        raise "the sandbox transaction cannot start: a transaction is already open on the connection"

      {_error_or_disconnect, err, conn_state} ->
        {:disconnect, err, conn_mod, conn_state}
    end
  end

  defp pre_checkin(:checkin, Sandbox.Connection, {conn_mod, conn_state, _in_transaction?}) do
    case conn_mod.handle_rollback([mode: :transaction], conn_state) do
      {:ok, _, conn_state} ->
        {:ok, conn_mod, conn_state}

      {:idle, _conn_state} ->
        raise "the sandbox transaction was already committed or rolled back"

      {_error_or_disconnect, err, conn_state} ->
        {:disconnect, err, conn_mod, conn_state}
    end
  end

  defp pre_checkin(_reason, Sandbox.Connection, {conn_mod, conn_state, _in_transaction?}),
    do: {:ok, conn_mod, conn_state}
end
