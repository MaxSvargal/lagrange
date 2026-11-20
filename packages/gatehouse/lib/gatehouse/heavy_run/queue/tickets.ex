defmodule Gatehouse.HeavyRun.Queue.Tickets do
  @moduledoc """
  The tickets of a heavy-run queue (`testing/FR-1239`) and the lock every
  reader and writer of them holds: the loopback port 31 below the queue's
  first seat, so the kernel frees it with its holder. A ticket is `ID.json`,
  written whole through a rename, and its run's output `ID.log` beside it.
  """
  @moduledoc tier: :internal

  @lock_retry_ms 20
  @lock_offset 31

  @doc """
  The queue's tickets in admission order: enqueued first, then by id. The
  aged run's publication `aged.json` (`testing/FR-1408`) is not a ticket.
  """
  @spec all(Path.t()) :: [map()]
  def all(queue) do
    queue
    |> Path.join("*.json")
    |> Path.wildcard()
    |> Enum.reject(&(Path.basename(&1) == "aged.json"))
    |> Enum.flat_map(&List.wrap(decode(&1)))
    |> Enum.sort_by(&{&1["enqueued"], &1["id"]})
  end

  @doc "Ticket `id`, or nil."
  @spec read(Path.t(), String.t()) :: map() | nil
  def read(queue, id), do: decode(path(queue, id))

  defp decode(path) do
    with {:ok, text} <- File.read(path),
         {:ok, ticket} <- JSON.decode(text) do
      ticket
    else
      _ -> nil
    end
  end

  @doc "Writes `ticket` whole, so a reader never sees half of it."
  @spec write(Path.t(), map()) :: :ok
  def write(queue, ticket) do
    path = path(queue, ticket["id"])
    temporary = "#{path}.#{System.pid()}"
    File.write!(temporary, JSON.encode!(ticket))
    File.rename!(temporary, path)
  end

  @doc "Removes ticket `id`, its log and its guard's signal record."
  @spec remove(Path.t(), String.t()) :: :ok
  def remove(queue, id) do
    File.rm(path(queue, id))
    File.rm(log_path(queue, id))
    File.rm(signal_path(queue, id))
    :ok
  end

  @doc "The path of ticket `id`."
  @spec path(Path.t(), String.t()) :: Path.t()
  def path(queue, id), do: Path.join(queue, "#{id}.json")

  @doc "The path of run `id`'s log."
  @spec log_path(Path.t(), String.t()) :: Path.t()
  def log_path(queue, id), do: Path.join(queue, "#{id}.log")

  @doc "The path where run `id`'s guard records each signal it got and its sender."
  @spec signal_path(Path.t(), String.t()) :: Path.t()
  def signal_path(queue, id), do: Path.join(queue, "#{id}.signal")

  @doc "The first seat port a queue directory belongs to."
  @spec port_of(Path.t()) :: pos_integer()
  def port_of(queue) do
    "queue-" <> port = Path.basename(queue)
    String.to_integer(port)
  end

  @doc "Whether the runner recorded in `ticket` still runs it."
  @spec alive?(map()) :: boolean()
  def alive?(%{"pid" => pid, "id" => id}) when is_binary(pid) and pid != "" do
    case File.read("/proc/#{pid}/cmdline") do
      {:ok, args} ->
        String.contains?(args, id)

      {:error, _} ->
        case System.cmd("ps", ["-ww", "-o", "args=", "-p", pid], stderr_to_stdout: true) do
          {args, 0} -> String.contains?(args, id)
          _ -> false
        end
    end
  end

  def alive?(_ticket), do: false

  @doc "The run's command line, for a record or a status line."
  @spec label(map()) :: String.t()
  def label(ticket), do: Enum.join(ticket["command"], " ")

  @doc "Runs `fun` holding the queue lock."
  @spec locked(Path.t(), (-> result)) :: result when result: term()
  def locked(queue, fun) do
    File.mkdir_p!(queue)
    socket = take_lock(port_of(queue) - @lock_offset)

    try do
      fun.()
    after
      :gen_tcp.close(socket)
    end
  end

  defp take_lock(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false, backlog: 1) do
      {:ok, socket} ->
        socket

      {:error, :eaddrinuse} ->
        Process.sleep(@lock_retry_ms)
        take_lock(port)

      {:error, reason} ->
        raise "cannot take the heavy run queue lock on port #{port}: #{:inet.format_error(reason)}"
    end
  end
end
