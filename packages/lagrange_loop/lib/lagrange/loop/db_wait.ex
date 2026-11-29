defmodule Lagrange.Loop.DbWait do
  @moduledoc """
  The wait of a `mix lagrange.loop` command for the loop database
  (`coding-loop/FR-734`, `coding-loop/FR-735`): an attempt refused because
  the database is at its connection limit, whose pool checkout timed out,
  or that found the migration lock held, is tried again after 1 second,
  doubling to 30, for at most 10 minutes. The first refusal and every 60
  seconds after it say how long the command has waited. Any other error
  ends the wait at once.
  """
  @moduledoc tier: :internal

  defmodule Probe do
    @moduledoc "One connection to the loop database, opened to learn whether it has room."
    @moduledoc tier: :internal
    @behaviour Postgrex.SimpleConnection

    @impl true
    def init(_args), do: {:ok, nil}

    @impl true
    def handle_result(_result, state), do: {:noreply, state}

    @impl true
    def notify(_channel, _payload, _state), do: :ok
  end

  @first 1_000
  @cap 30_000
  @line 60_000
  @bound 600_000
  @full ~r/too many connections|remaining connection slots|connection limit exceeded/i

  @doc """
  Calls `attempt` (`{:ok, value}` or `{:error, exception}`) until it
  succeeds, fails for good or passed the bound: `{:ok, value}`, `{:error,
  exception}` or `{:error, :bound}`. Options: `:say` (called with each
  wait line), `:now` (milliseconds) and `:sleep`.
  """
  @spec run((-> {:ok, value} | {:error, Exception.t()}), keyword()) ::
          {:ok, value} | {:error, Exception.t() | :bound}
        when value: term()
  def run(attempt, opts \\ []) do
    opts =
      Keyword.merge(
        [
          say: fn line -> Mix.shell().info(line) end,
          now: fn -> System.monotonic_time(:millisecond) end,
          sleep: &Process.sleep/1
        ],
        opts
      )

    try_again(attempt, nil, @first, opts)
  end

  # `at` is `{first refusal, next line}`, or nil before the first refusal.
  defp try_again(attempt, at, pause, opts) do
    with {:error, error} <- attempt.() do
      now = opts[:now].()
      {from, line} = at || {now, now}

      cond do
        not full?(error) ->
          {:error, error}

        now - from >= @bound ->
          {:error, :bound}

        true ->
          line = said(now, from, line, opts)
          opts[:sleep].(Enum.min([pause, line - now, from + @bound - now]))
          try_again(attempt, {from, line}, min(pause * 2, @cap), opts)
      end
    end
  end

  defp said(now, from, line, opts) when now >= line do
    opts[:say].("waiting for a loop database connection: #{div(now - from, 1000)}s")
    line + @line
  end

  defp said(_now, _from, line, _opts), do: line

  @doc "Whether `error` says the database has no room now: its limit, a checkout timeout or a held lock."
  @spec full?(Exception.t()) :: boolean()
  def full?(%{postgres: %{code: code}}) when code in [:too_many_connections, :lock_not_available],
    do: true

  def full?(%DBConnection.ConnectionError{reason: :queue_timeout}), do: true
  def full?(error), do: Exception.message(error) =~ @full

  @doc "Opens and closes one connection with the `config` of a repo: `{:ok, :connected}` or `{:error, exception}`."
  @spec connect(keyword()) :: {:ok, :connected} | {:error, Exception.t()}
  def connect(config) do
    {pid, ref} =
      spawn_monitor(fn ->
        Process.flag(:trap_exit, true)
        opts = config |> Keyword.drop([:name, :pool]) |> Keyword.put(:auto_reconnect, false)
        # The refusal is the result; the library would log it too, at each attempt.
        Logger.put_module_level(Postgrex.SimpleConnection, :none)
        result = Postgrex.SimpleConnection.start_link(Probe, [], opts)
        Logger.delete_module_level(Postgrex.SimpleConnection)
        with {:ok, conn} <- result, do: :gen_statem.stop(conn)
        exit({:probed, result})
      end)

    receive do
      {:DOWN, ^ref, :process, ^pid, {:probed, {:ok, _}}} ->
        {:ok, :connected}

      {:DOWN, ^ref, :process, ^pid, {:probed, {:error, %_{} = error}}} ->
        {:error, error}

      {:DOWN, ^ref, :process, ^pid, reason} ->
        {:error, RuntimeError.exception("could not connect: " <> inspect(reason))}
    end
  end

  @doc "Whether a connection of `repo`'s started pool answers: `{:ok, :connected}` or `{:error, exception}`."
  @spec checkout(module()) :: {:ok, :connected} | {:error, Exception.t()}
  def checkout(repo) do
    with {:ok, _} <- repo.query("SELECT 1"), do: {:ok, :connected}
  end

  @doc """
  Whether `repo`'s migration lock is free: `{:ok, :free}` or `{:error, exception}`.
  The migrator takes the lock itself right after; a migration that slips
  between the two is waited for inside the migrator.
  """
  @spec migration_lock(module()) :: {:ok, :free} | {:error, Exception.t()}
  def migration_lock(repo) do
    repo.transaction(fn ->
      case repo.query("LOCK TABLE schema_migrations IN SHARE UPDATE EXCLUSIVE MODE NOWAIT") do
        {:ok, _} -> :free
        {:error, error} -> repo.rollback(error)
      end
    end)
    |> case do
      {:error, %{postgres: %{code: :undefined_table}}} -> {:ok, :free}
      result -> result
    end
  rescue
    error in DBConnection.ConnectionError -> {:error, error}
  end
end
