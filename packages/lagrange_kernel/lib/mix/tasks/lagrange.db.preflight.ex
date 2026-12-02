defmodule Mix.Tasks.Lagrange.Db.Preflight do
  use Boundary, classify_to: Lagrange.Platform.Migrations
  @shortdoc "Refuses to start a suite whose database is not accepting connections"

  @moduledoc """
  Opens one TCP connection to the server the product's repo is configured for, and
  fails with the command that fixes it when nothing answers.

  ## Why a separate step rather than letting Ecto say it

  Ecto does say it, eventually, and what it says is not usable. A suite pointed
  at a dead server boots the endpoint, starts the pool, and then fails inside
  whichever test happened to touch the database first -- so the operator reads
  a `DBConnection.ConnectionError` under a test name that has nothing to do
  with the cause, repeated once per test, several hundred times. With
  the dev database stopped, the useful information is one line in a 3,000-line
  scroll, and the visible symptom is "the suite is failing".

  One connection attempt before anything boots costs a few milliseconds and
  reports the actual problem in the first line of output.

  ## Why it does not start the server for you by default

  `mix test` starting a long-lived container as a side effect is a surprise:
  the container is still running when the suite ends, on a port the operator
  did not ask to have bound. Set `LAGRANGE_DB_AUTOSTART=1` and this will run the
  compose service and wait for it -- opt in, so the operator who wants that
  convenience has said so, and the one who does not gets a command to copy.

  The compose file is `config :lagrange_kernel, :dev_compose` (a path from the
  repository root). Unset, nothing is started and the task only reports.

  ## Waiting for free connections

  `--need N --deadline MIN` waits until N connections are free on the server, or
  the deadline passes, and then fails naming the need, the free count and the
  sessions holding the server grouped by `application_name` (`testing/FR-1253`).
  Without `--need` it checks one connection only.

  ## Scope

  A suite that starts a Postgres of its own does not need this. This is for the
  apps that connect to a server they did not create.

      mix lagrange.db.preflight
      mix lagrange.db.preflight --need 16 --deadline 10
  """

  use Mix.Task

  # `app.config` evaluates `config/test.exs` and stops there. It deliberately
  # does NOT start the application, because starting it is what connects the
  # pool -- the thing this task exists to check before it happens.
  @requirements ["app.config"]

  @service "postgres"
  @connect_timeout 2_000
  @autostart_timeout 60_000

  @need_every_ms 5_000

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [need: :integer, deadline: :integer])
    config = Lagrange.Platform.Release.repo().config()
    host = Keyword.fetch!(config, :hostname)
    port = Keyword.fetch!(config, :port)

    case reachable?(host, port) do
      :ok ->
        :ok

      {:error, reason} ->
        if autostart?() do
          autostart(host, port, reason)
        else
          Mix.raise(unreachable_message(host, port, reason))
        end
    end

    with need when is_integer(need) <- opts[:need],
         {:error, message} <-
           await_free(need,
             probe: fn -> probe(config) end,
             deadline_ms: Keyword.get(opts, :deadline, 0) * 60_000,
             server: "#{host}:#{port}"
           ) do
      Mix.raise(message)
    end

    :ok
  end

  @doc """
  Waits until `need` connections are free, polling `opts[:probe]` every 5 s until
  `opts[:deadline_ms]` passes. The probe answers `{:ok, free, holders}`, `holders`
  being `{application_name, count}` pairs, or `{:error, reason}`. `:clock` and
  `:sleep` go to `Lagrange.Poll.until/2`.
  """
  @spec await_free(pos_integer(), keyword()) :: :ok | {:error, String.t()}
  def await_free(need, opts) do
    probe = Keyword.fetch!(opts, :probe)

    fn ->
      case probe.() do
        {:ok, free, _holders} when free >= need -> {:halt, :ok}
        reading -> {:cont, reading}
      end
    end
    |> Lagrange.Poll.until(
      [timeout_ms: Keyword.fetch!(opts, :deadline_ms), every_ms: @need_every_ms] ++
        Keyword.take(opts, [:clock, :sleep])
    )
    |> case do
      :ok -> :ok
      {:timeout, reading} -> {:error, short_message(need, reading, opts[:server])}
    end
  end

  defp short_message(need, {:ok, free, holders}, server) do
    held =
      holders
      |> Enum.group_by(&holder/1, &elem(&1, 1))
      |> Enum.map(fn {name, counts} -> {name, Enum.sum(counts)} end)
      |> Enum.sort_by(fn {name, count} -> {-count, name} end)
      |> Enum.map_join(", ", fn {name, count} -> "#{name} #{count}" end)

    "#{need} connections needed, #{free} free on #{server || "the server"} at the deadline; " <>
      "holders by application_name: #{if held == "", do: "none", else: held}"
  end

  defp short_message(need, {:error, reason}, server) do
    "#{need} connections needed, and the free count on #{server || "the server"} " <>
      "could not be read at the deadline: #{inspect(reason)}"
  end

  # A session name `lagrange-loop:run:ID` is held by `lagrange-loop:run`; no name is `unnamed`.
  defp holder({name, _count}) when name in [nil, ""], do: "unnamed"

  defp holder({name, _count}),
    do: name |> String.split(":") |> Enum.take(2) |> Enum.join(":")

  @free_sql """
  SELECT current_setting('max_connections')::int
    - current_setting('superuser_reserved_connections')::int
    - (SELECT count(*) FROM pg_stat_activity WHERE backend_type = 'client backend')::int
  """

  @holders_sql """
  SELECT application_name, count(*)::int FROM pg_stat_activity
  WHERE backend_type = 'client backend' GROUP BY application_name
  """

  defp probe(config) do
    Lagrange.Platform.Release.Database.with_conn(config, fn conn ->
      with {:ok, %{rows: [[free]]}} <- Postgrex.query(conn, @free_sql, []),
           {:ok, %{rows: rows}} <- Postgrex.query(conn, @holders_sql, []) do
        {:ok, free, Enum.map(rows, &List.to_tuple/1)}
      end
    end)
  end

  defp reachable?(host, port) do
    # ⚠️ `:gen_tcp`, not `Postgrex`: a Postgrex attempt also fails on a missing
    # role or wrong password, which have different fixes. This asks only
    # whether anything is listening, so the message below can be specific.
    case :gen_tcp.connect(to_charlist(host), port, [:binary, active: false], @connect_timeout) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp autostart(host, port, reason) do
    compose = Lagrange.Config.get_env(:lagrange_kernel, :dev_compose)
    root = compose && repo_root(compose)

    if is_nil(root) do
      Mix.raise(unreachable_message(host, port, reason))
    end

    if is_nil(System.find_executable("docker")) do
      Mix.raise("""
      LAGRANGE_DB_AUTOSTART is set and nothing is listening on #{host}:#{port},
      but `docker` is not on PATH, so there is nothing here to start.

      #{unreachable_message(host, port, reason)}
      """)
    end

    Mix.shell().info("==> starting the #{@service} service from #{compose}")

    {out, status} =
      System.cmd("docker", ["compose", "-f", compose, "up", "-d", @service],
        cd: root,
        stderr_to_stdout: true
      )

    if status != 0 do
      Mix.raise("`docker compose up -d #{@service}` failed with status #{status}.\n\n#{out}")
    end

    # ⚠️ Polls the port rather than trusting `up -d`: Postgres refuses TCP during
    # its init scripts while accepting unix-socket connections.
    wait_for(host, port, compose)
  end

  # ⚠️ A deadline, not a countdown: an attempt costs anywhere from microseconds
  # (`:econnrefused`) to the full connect timeout (a port that stalls).
  defp wait_for(host, port, compose) do
    fn ->
      case reachable?(host, port) do
        :ok -> {:halt, :ok}
        {:error, _} = refused -> {:cont, refused}
      end
    end
    |> Lagrange.Poll.until(timeout_ms: @autostart_timeout, every_ms: 1_000)
    |> case do
      :ok ->
        Mix.shell().info("==> #{host}:#{port} is accepting connections")
        :ok

      {:timeout, _refused} ->
        exhausted(host, port, compose)
    end
  end

  defp exhausted(host, port, compose) do
    Mix.raise("""
    Started the #{@service} service, but #{host}:#{port} never began accepting
    connections within #{div(@autostart_timeout, 1_000)}s.

        docker compose -f #{compose} logs #{@service}
    """)
  end

  # Walks up from the current directory rather than deriving the root from
  # `__DIR__`, which is a compile-time path and is wrong for anyone who moved
  # or vendored the checkout. Returns nil rather than raising, so the caller
  # can fall back to the message that needs no root at all.
  defp repo_root(compose) do
    Enum.find(ancestors(File.cwd!()), &File.exists?(Path.join(&1, compose)))
  end

  defp ancestors(dir) do
    Stream.unfold(dir, fn
      nil -> nil
      "/" -> {"/", nil}
      d -> {d, Path.dirname(d)}
    end)
    |> Enum.take(10)
  end

  # `:inet.format_error/1` answers "unknown POSIX error" for `:timeout`, which
  # is the one failure here an operator most needs named: a port that accepts
  # the TCP handshake and then says nothing is a different problem from a port
  # with nothing behind it.
  defp describe(:timeout), do: "no response within #{div(@connect_timeout, 1_000)}s"
  defp describe(reason), do: :inet.format_error(reason)

  defp start_hint do
    case Lagrange.Config.get_env(:lagrange_kernel, :dev_compose) do
      nil ->
        "Start the database this suite is configured for."

      compose ->
        """
        Start the development server, from the repository root:

            docker compose -f #{compose} up -d #{@service}

        Or have this step start it for you, every run:

            LAGRANGE_DB_AUTOSTART=1 mix test
        """
    end
  end

  defp autostart? do
    Lagrange.Env.get("LAGRANGE_DB_AUTOSTART") in ~w(1 true)
  end

  defp unreachable_message(host, port, reason) do
    """
    Nothing is accepting connections on #{host}:#{port} (#{describe(reason)}).

    The product's repo is configured for that address, so every test that touches the
    database will fail, and none of them will say why.

    #{start_hint()}

    Or point the suite somewhere else, from a file rather than the command line
    (`LAGRANGE_DB_PASS` lives beside these, and a value on a command line is in
    argv, which every process on this machine can read):

        LAGRANGE_DB_HOST, LAGRANGE_DB_PORT in .env
    """
  end
end
