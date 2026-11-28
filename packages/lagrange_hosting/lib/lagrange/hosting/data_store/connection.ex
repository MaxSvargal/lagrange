defmodule Lagrange.Hosting.DataStore.Connection do
  @moduledoc """
  A connection to the sandbox database server: opened in a process that owns
  it, probed with `SELECT 1` before it is handed back, and closed by stopping
  it and releasing its owner.

  A refused credential answers `{:error, reason}` promptly rather than as a
  pool timeout, so a caller can tell "the server refused this" from "the
  server was slow".
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.DataStore

  @doc """
  Opens a connection as `role` against `database`, for the conformance suite.

  The conformance suite uses this to prove the grants *restrict* — that sandbox
  A's credential is refused against sandbox B's database and against the
  platform database.
  """
  @spec connect_as(String.t(), String.t(), String.t()) :: {:ok, pid()} | {:error, term()}
  def connect_as(role, secret, database) do
    DataStore.config()
    |> Keyword.merge(
      username: role,
      password: secret,
      database: database,
      # ⚠️ Without these a refused connection surfaces as a pool timeout, indistinguishable
      # from a slow server.
      backoff_type: :stop,
      max_restarts: 0,
      queue_target: 500,
      queue_interval: 500
    )
    |> Keyword.drop([:maintenance_database])
    |> start_connection()
  end

  @doc "Runs a statement on an open connection, for the conformance suite."
  @spec query(pid(), String.t()) :: {:ok, term()} | {:error, term()}
  def query(conn, statement) do
    case Postgrex.query(conn, statement, []) do
      {:ok, result} -> {:ok, result}
      {:error, error} -> {:error, error}
    end
  end

  @doc "Closes a connection opened by `connect_as/3`."
  @spec close(pid()) :: :ok
  def close(conn) when is_pid(conn) do
    owner = Process.delete({Lagrange.Hosting.DataStore, :owner, conn})

    try do
      GenServer.stop(conn, :normal, 5_000)
    catch
      :exit, _ -> :ok
    end

    if is_pid(owner), do: send(owner, :close)
    :ok
  end

  # ⚠️ Every exit path closes the connection, the failing ones included: a path that
  # returns without closing leaks the owner process and a backend per attempt.
  @doc false
  def with_connection(target, fun) do
    case connect(target) do
      {:ok, conn} ->
        try do
          fun.(conn)
        after
          close(conn)
        end

      error ->
        error
    end
  end

  defp connect(:maintenance) do
    cfg = DataStore.config()

    cfg
    |> Keyword.put(:database, Keyword.fetch!(cfg, :maintenance_database))
    |> Keyword.drop([:maintenance_database])
    |> start_connection()
  end

  defp connect({:database, name}) do
    DataStore.config()
    |> Keyword.put(:database, name)
    |> Keyword.drop([:maintenance_database])
    |> start_connection()
  end

  @doc false
  def start_connection(opts) do
    # ⚠️ A throwaway owner process holds the `Postgrex` link, so the caller need not trap
    # exits and a refused credential is an answer rather than a crash.
    caller = self()

    owner =
      spawn(fn ->
        Process.flag(:trap_exit, true)
        watch = Process.monitor(caller)
        result = do_start_connection(opts)
        send(caller, {:connection_result, self(), result})

        # ⚠️ Stay alive: the connection is linked to this process, and exiting closes it.
        receive do
          :close ->
            :ok

          {:DOWN, ^watch, :process, _caller, _reason} ->
            with {:ok, conn} <- result, do: close(conn)
        end
      end)

    receive do
      {:connection_result, ^owner, {:ok, conn}} ->
        Process.put({Lagrange.Hosting.DataStore, :owner, conn}, owner)
        {:ok, conn}

      {:connection_result, ^owner, error} ->
        send(owner, :close)
        error
    after
      15_000 ->
        Process.exit(owner, :kill)
        {:error, :connection_timeout}
    end
  end

  defp do_start_connection(opts) do
    case Postgrex.start_link(opts) do
      {:ok, conn} ->
        # ⚠️ The wait is bounded but not zero: the refusal EXIT takes ~20ms, and `after 0`
        # turns a clean refusal into `:connection_timeout`.
        receive do
          {:EXIT, ^conn, reason} -> {:error, refusal(reason)}
        after
          250 -> probe(conn)
        end

      {:error, error} ->
        {:error, error}
    end
  end

  defp refusal({%Postgrex.Error{} = error, _stack}), do: error
  defp refusal(%Postgrex.Error{} = error), do: error
  defp refusal(reason), do: {:refused, reason}

  defp probe(conn) do
    case Postgrex.query(conn, "SELECT 1", []) do
      {:ok, _} ->
        {:ok, conn}

      {:error, error} ->
        # `close/1` would look for an owner registration that does not exist
        # yet -- this runs *inside* the owner. Stop the connection directly.
        try do
          GenServer.stop(conn, :normal, 5_000)
        catch
          :exit, _ -> :ok
        end

        {:error, error}
    end
  end
end
