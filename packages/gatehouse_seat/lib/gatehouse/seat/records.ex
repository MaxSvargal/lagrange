defmodule Gatehouse.Seat.Records do
  @moduledoc """
  The seat's ports and the records beside them (`gates/FR-056`): a lock
  port, the share ports and the light ports below it, one holder record per
  held port and one waiter record per waiting run. A record whose port is
  free, or whose process is gone, is removed by the next reader.
  """

  alias Gatehouse.Seat

  @port 46_800
  @shares 32
  @light_shares 2

  @doc "The live holders, each record with its `port`."
  @spec holders(keyword()) :: [map()]
  def holders(opts \\ []) do
    for port <- share_ports(opts) ++ light_ports(opts), holder = holder(port, opts), do: holder
  end

  defp holder(port, opts) do
    path = record_path(port, opts)

    cond do
      free?(port) ->
        File.rm(path)
        nil

      record = read(path) ->
        Map.put(record, "port", port)

      port in light_ports(opts) ->
        %{
          "run" => "port #{port}",
          "kind" => "light",
          "cpu" => 0,
          "memory_mb" => 0,
          "port" => port
        }

      true ->
        %{cpus: cpus} = Seat.capacity(opts)

        %{
          "run" => "port #{port}",
          "kind" => "gate",
          "cpu" => max(1, div(cpus, 4)),
          "memory_mb" => Seat.default_memory_mb(opts),
          "port" => port
        }
    end
  end

  @doc "The live waiters in arrival order, each record with its `path`."
  @spec waiters(keyword()) :: [map()]
  def waiters(opts \\ []) do
    dir = Path.join(Seat.dir(opts), "waiters")

    names =
      case File.ls(dir) do
        {:ok, names} -> names |> Enum.filter(&String.ends_with?(&1, ".json")) |> Enum.sort()
        _ -> []
      end

    records = for name <- names, path = Path.join(dir, name), do: {path, read(path)}
    pids = for {_, %{"pid" => pid}} <- records, into: MapSet.new(), do: pid
    live = MapSet.filter(pids, &alive?/1)

    for {path, record} <- records, waiter = live_record(path, record, live), do: waiter
  end

  defp live_record(path, %{"pid" => pid} = record, live) do
    if pid in live, do: Map.put(record, "path", path), else: drop(path)
  end

  defp live_record(path, _, _), do: drop(path)

  defp drop(path) do
    File.rm(path)
    nil
  end

  @doc "Queues `request` as a waiter unless it already waits."
  @spec queue(Seat.request(), [map()], keyword()) :: :ok | {:error, term()}
  def queue(request, waiters, opts) do
    queue(request, record(request), waiters, opts)
  end

  defp queue(request, record, waiters, opts) do
    if Enum.any?(waiters, &(&1["run"] == request.run)) do
      :ok
    else
      name = "#{System.os_time(:microsecond)}-#{request.run}.json"
      write(Path.join([Seat.dir(opts), "waiters", name]), record)
    end
  end

  @doc """
  Queues `request` for `scope`, a seat outside this one's capacity (a
  product's heavy-run ports until `gate_slot.exs` goes): it is listed in
  the one wait list and ordered among the waiters of its scope, and the
  seat's own admission passes over it.
  """
  @spec join(Seat.request(), String.t(), keyword()) :: :ok | {:error, term()}
  def join(request, scope, opts) do
    record = Map.put(record(request), "scope", scope)
    locked(opts, fn -> queue(request, record, waiters(opts), opts) end)
  end

  @doc "Whether no live waiter of `request`'s scope arrived before it."
  @spec first?(Seat.request(), keyword()) :: boolean()
  def first?(request, opts) do
    waiters = waiters(opts)
    scope = Enum.find_value(waiters, &(&1["run"] == request.run && &1["scope"]))

    waiters
    |> Enum.filter(&(&1["scope"] == scope))
    |> Enum.take_while(&(&1["run"] != request.run)) == []
  end

  @doc "Takes `request` out of the wait list."
  @spec leave(Seat.request(), keyword()) :: :ok
  def leave(request, opts) do
    for %{"run" => run, "path" => path} <- waiters(opts), run == request.run, do: File.rm(path)
    :ok
  end

  @doc "The record that names `request`."
  @spec record(Seat.request()) :: map()
  def record(request) do
    %{
      "run" => request.run,
      "rung" => request.rung,
      "kind" => Atom.to_string(request.kind),
      "worktree" => request.worktree,
      "label" => request.label,
      "pid" => request.pid,
      "cpu" => request.cpu,
      "memory_mb" => request.memory_mb,
      "since" => System.os_time(:second)
    }
  end

  @doc "Listens on the first free port of `ports`."
  @spec bind([pos_integer()]) :: {:ok, port(), pos_integer()} | :full
  def bind(ports) do
    Enum.find_value(ports, :full, fn port ->
      case listen(port) do
        {:ok, socket} -> {:ok, socket, port}
        {:error, _} -> nil
      end
    end)
  end

  @doc "Runs `fun` under the lock port, so a dead holder of the lock frees it too."
  @spec locked(keyword(), (-> result)) :: result when result: term()
  def locked(opts, fun, tries \\ 1500) do
    case listen(opts[:port] || @port) do
      {:ok, lock} ->
        try do
          fun.()
        after
          :gen_tcp.close(lock)
        end

      {:error, :eaddrinuse} when tries > 0 ->
        Process.sleep(20)
        locked(opts, fun, tries - 1)

      {:error, _} ->
        fun.()
    end
  end

  @doc "The ports that hold capacity shares."
  @spec share_ports(keyword()) :: [pos_integer()]
  def share_ports(opts) do
    first = opts[:port] || @port
    for index <- 1..(opts[:shares] || @shares), do: first - index
  end

  @doc "The ports of the light shares, outside the capacity."
  @spec light_ports(keyword()) :: [pos_integer()]
  def light_ports(opts) do
    below = (opts[:port] || @port) - (opts[:shares] || @shares)
    for index <- 1..(opts[:light_shares] || @light_shares), do: below - index
  end

  @doc "Whether no process listens on `port`."
  @spec free?(pos_integer()) :: boolean()
  def free?(port) do
    case listen(port) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        true

      {:error, :eaddrinuse} ->
        false

      {:error, _} ->
        true
    end
  end

  defp listen(port), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false, backlog: 1)

  @doc "The holder record of `port`."
  @spec record_path(pos_integer(), keyword()) :: Path.t()
  def record_path(port, opts), do: Path.join([Seat.dir(opts), "holders", "#{port}.json"])

  @doc "The record at `path`, or nil."
  @spec read(Path.t()) :: map() | nil
  def read(path) do
    with {:ok, text} <- File.read(path),
         {:ok, %{"run" => _} = record} <- JSON.decode(text) do
      record
    else
      _ -> nil
    end
  end

  @doc "Writes `record` to `path` through a rename, so a reader never meets half a record."
  @spec write(Path.t(), map()) :: :ok | {:error, term()}
  def write(path, record) do
    temporary = "#{path}.#{System.pid()}"

    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(temporary, JSON.encode!(record)),
         do: File.rename(temporary, path)
  end

  defp alive?(pid) do
    to_string(pid) == System.pid() or
      case System.cmd("ps", ["-o", "stat=", "-p", to_string(pid)], stderr_to_stdout: true) do
        {state, 0} -> not String.starts_with?(String.trim(state), "Z")
        _ -> false
      end
  end
end
