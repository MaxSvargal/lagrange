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

  @doc "Writes the record of `port` for this process and returns its token."
  @spec write(pos_integer(), String.t()) :: String.t()
  def write(port, label) do
    token = "#{System.pid()}-#{System.os_time()}"
    path = path(port)
    File.mkdir_p!(Path.dirname(path))

    record = %{
      token: token,
      label: label,
      pid: System.pid(),
      dir: File.cwd!(),
      since: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    }

    temporary = "#{path}.#{token}"
    File.write!(temporary, JSON.encode!(record))
    rename(temporary, path, port in host_seats())
    token
  end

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
