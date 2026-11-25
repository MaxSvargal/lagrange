defmodule Gatehouse.HeavyRun.Records do
  @moduledoc """
  The record beside a heavy-run seat that says who holds it, for a waiter to
  print (`testing/FR-935`), and the host seats a host bounds every product's
  runs with (`testing/FR-1231`). A product seat's record is in the account's
  state directory; a host seat's is in `/tmp`, for every account to read.
  """
  @moduledoc tier: :internal

  @host_port 47_000
  @host_port_env "GATEHOUSE_HOST_HEAVY_PORT"
  @host_runs_env "GATEHOUSE_HOST_HEAVY_RUNS"

  @doc "The host seats, none unless `GATEHOUSE_HOST_HEAVY_RUNS` names a count, or the ports of the `:host_seats` override a test sets."
  @spec host_seats() :: [pos_integer()]
  def host_seats do
    case Gatehouse.Config.override(:host_seats) do
      ports when is_list(ports) -> ports
      nil -> env_host_seats()
    end
  end

  defp env_host_seats do
    case Integer.parse(System.get_env(@host_runs_env, "")) do
      {count, ""} when count > 0 -> for index <- 0..(count - 1), do: host_port() - 2 * index
      _ -> []
    end
  end

  defp host_port do
    case Integer.parse(System.get_env(@host_port_env, "")) do
      {port, ""} when port > 0 -> port
      _ -> @host_port
    end
  end

  @doc """
  Writes the record of `port` for this process and returns its token. The
  record names the holder's account and repo (`testing/FR-1417`); a reader
  accepts a record without them, as an older holder writes.
  """
  @spec write(pos_integer(), String.t(), map()) :: String.t()
  def write(port, label, extra \\ %{}) do
    if port not in host_seats(), do: Gatehouse.HeavyRun.Board.clear(port)
    token = "#{System.pid()}-#{System.os_time()}"
    path = path(port)
    File.mkdir_p!(Path.dirname(path))
    dir = File.cwd!()

    record =
      Map.merge(extra, %{
        token: token,
        label: label,
        pid: System.pid(),
        dir: dir,
        account: account(),
        repo: repo(dir),
        since: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      })

    temporary = "#{path}.#{token}"
    File.write!(temporary, JSON.encode!(record))
    rename(temporary, path, port in host_seats())
    token
  end

  # The user name: `USER`, else `whoami`.
  defp account do
    with nil <- System.get_env("USER"),
         {name, 0} <- System.cmd("whoami", [], stderr_to_stdout: true) do
      String.trim(name)
    else
      name when is_binary(name) -> name
      _ -> nil
    end
  end

  # The top level of the git work tree of `dir`, else `dir`: the nearest
  # directory with a `.git` entry, a worktree's file included. It runs no
  # command: the seat is held while the record is unwritten, and a waiter
  # would name a holder with no record for as long as a `git` took.
  defp repo(dir), do: top(Path.expand(dir)) || dir

  defp top(dir) do
    cond do
      File.exists?(Path.join(dir, ".git")) -> dir
      Path.dirname(dir) == dir -> nil
      true -> top(Path.dirname(dir))
    end
  end

  @doc """
  The holder `record` names, for a line: `ACCOUNT REPO`, the part an older
  record lacks left out, or nil when it lacks both.
  """
  @spec owner(map()) :: String.t() | nil
  def owner(record) do
    case Enum.reject([record["account"], record["repo"]], &(&1 in [nil, ""])) do
      [] -> nil
      parts -> Enum.join(parts, " ")
    end
  end

  @doc """
  What holds seat `port`, for a queued run's `waiting` (`testing/FR-1414`):
  `seat P held by LABEL, pid N, ACCOUNT REPO, for M min`, or `seat P held,
  no record` when its record is missing or names a gone process.
  """
  @spec held_by(pos_integer()) :: String.t()
  def held_by(port) do
    with %{"label" => label, "pid" => pid} = record <- live(port),
         minutes when is_integer(minutes) <- minutes(record) do
      owner = if owner = owner(record), do: ", #{owner}", else: ""
      "seat #{port} held by #{label}, pid #{pid}#{owner}, for #{minutes} min"
    else
      _ -> "seat #{port} held, no record"
    end
  end

  @doc """
  Every held seat of the account, its guest port among them, and every held host seat, each with the
  record of its live holder or nil (`testing/FR-1415`). A seat is held when
  its port does not bind; a free port is bound for a moment and released at
  once, as `Gatehouse.HeavyRun.waits?/0` probes.
  """
  @spec held() :: [{pos_integer(), map() | nil}]
  def held do
    for port <- Gatehouse.HeavyRun.seats() ++ guest_seat() ++ host_seats(),
        held?(port),
        do: {port, live(port)}
  end

  @doc """
  The `status` line of a held seat: `seat P  LABEL  pid N  ACCOUNT REPO  M
  min`, or `seat P  held, no record`.
  """
  @spec line({pos_integer(), map() | nil}) :: String.t()
  def line({port, record}) do
    with %{"label" => label, "pid" => pid} <- record,
         minutes when is_integer(minutes) <- minutes(record) do
      owner = if owner = owner(record), do: "  #{owner}", else: ""
      "seat #{port}  #{label}  pid #{pid}#{owner}  #{minutes} min"
    else
      _ -> "seat #{port}  held, no record"
    end
  end

  # The guest port while a guest of this account has its record there.
  defp guest_seat do
    port = Gatehouse.HeavyRun.guest_port()
    if match?(%{"guest" => true}, read(port)), do: [port], else: []
  end

  defp held?(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        false

      {:error, :eaddrinuse} ->
        true

      {:error, _reason} ->
        false
    end
  end

  # The record of `port` while the process it names lives.
  defp live(port) do
    with %{"pid" => pid} = record <- read(port),
         true <- alive?(pid) do
      record
    else
      _ -> nil
    end
  end

  defp minutes(%{"since" => since}) do
    case DateTime.from_iso8601(since) do
      {:ok, at, _offset} -> div(DateTime.diff(DateTime.utc_now(), at), 60)
      _ -> nil
    end
  end

  defp minutes(_record), do: nil

  @doc "Whether OS process `pid` lives."
  @spec alive?(String.t() | integer()) :: boolean()
  def alive?(pid),
    do: match?({_, 0}, System.cmd("ps", ["-p", to_string(pid)], stderr_to_stdout: true))

  # A host seat's record left by another account's dead holder cannot be
  # replaced in `/tmp`; the seat is still this run's, and a waiter names the
  # port instead.
  defp rename(temporary, path, host?) do
    case File.rename(temporary, path) do
      :ok ->
        :ok

      {:error, _reason} when host? ->
        File.rm(temporary)

      {:error, reason} ->
        raise File.RenameError,
          reason: reason,
          action: "rename",
          source: temporary,
          destination: path
    end
  end

  @doc "The record of `port`, or nil."
  @spec read(pos_integer()) :: map() | nil
  def read(port) do
    with {:ok, text} <- File.read(path(port)),
         {:ok, record} <- JSON.decode(text) do
      record
    else
      _ -> nil
    end
  end

  @doc "Where the record of `port` is."
  @spec path(pos_integer()) :: Path.t()
  def path(port) do
    if port in host_seats(),
      do: "/tmp/gatehouse-host-heavy-#{port}",
      else: Path.join(state_dir(), "gatehouse/heavy-#{port}")
  end

  @doc "The account's state directory, `XDG_STATE_HOME` or `~/.local/state`."
  @spec state_dir() :: Path.t()
  def state_dir,
    do: Gatehouse.Config.env("XDG_STATE_HOME") || Path.join(System.user_home!(), ".local/state")
end
