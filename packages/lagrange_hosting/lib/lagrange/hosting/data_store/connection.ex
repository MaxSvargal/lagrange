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
      # Without these, a refused connection surfaces as a **pool timeout**:
      # `Postgrex` retries the rejected handshake in the background and the
      # caller waits out `queue_target` before getting a `DBConnection.Error`
      # that says the pool was busy. The conformance suite has to
      # distinguish "the server refused this credential" from "the server was
      # slow", and those two arrive identically otherwise.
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

  # ⚠️ Every exit path closes the connection, the failing ones included.
  #
  # `close/1` stops the owner process `start_connection/1` spawns, which holds
  # the `Postgrex` link; a path that returns without closing leaks both,
  # accumulating one process and one backend per failed attempt. `after` also
  # covers a raise.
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
    # Run in a throwaway process rather than trapping exits in the caller.
    #
    # `Postgrex.start_link/1` links, and `backoff_type: :stop` (set by
    # `connect_as/3`) makes a refused handshake terminate the connection
    # process. Trapping exits in the caller would change the caller's
    # semantics for the duration -- in a test process that means swallowing
    # signals the test itself was waiting on.
    #
    # An owner process isolates both: it holds the link, survives or dies on
    # its own, and reports the outcome as a message. A refused credential is
    # then an answer rather than a crash.
    caller = self()

    owner =
      spawn(fn ->
        Process.flag(:trap_exit, true)
        watch = Process.monitor(caller)
        result = do_start_connection(opts)
        send(caller, {:connection_result, self(), result})

        # Stay alive: the connection is linked to this process, so exiting here
        # would close the very connection just handed back. A caller that dies
        # without `close/1` closes it too.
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
        # `start_link/1` returns before the handshake, and with
        # `backoff_type: :stop` (set by `connect_as/3`) a refused credential
        # arrives as an EXIT from the connection process rather than as an error
        # from the next query. The owner traps exits, so it lands here.
        #
        # The wait is bounded but not zero. The EXIT takes ~20ms, so `after 0`
        # misses it every time and the `SELECT 1` below then blocks until the
        # caller's timeout -- turning a clean, fast refusal into
        # `:connection_timeout`, which is indistinguishable from the server
        # being down. That distinction is the entire point of the grant checks.
        receive do
          {:EXIT, ^conn, reason} -> {:error, refusal(reason)}
        after
          250 -> probe(conn)
        end

      {:error, error} ->
        {:error, error}
    end
  end

  # PostgreSQL's own reason reaches the log but not this process: with
  # `backoff_type: :stop` the connection dies as `:killed`, and the SQLSTATE is
  # gone by the time the EXIT arrives. Normalised to `{:refused, reason}` so
  # callers get a stable shape -- the grant checks need "refused" versus
  # "connected", not the code.
  defp refusal({%Postgrex.Error{} = error, _stack}), do: error
  defp refusal(%Postgrex.Error{} = error), do: error
  defp refusal(reason), do: {:refused, reason}

  # A no-op query, so that a credential problem is reported as a connection
  # refusal rather than as a failure of whichever statement happened to run
  # first.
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
