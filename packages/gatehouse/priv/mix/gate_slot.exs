defmodule Gatehouse.GateSlot do
  @moduledoc """
  Gate runs on one machine take a slot from one pool (`testing/FR-1181`),
  before Mix compiles anything for them. A project's `mix.exs` loads this
  file before its dependencies compile and wraps its gate aliases:

      Code.require_file("deps/gatehouse/priv/mix/gate_slot.exs", __DIR__)
      # in aliases/0:
      precommit: Gatehouse.GateSlot.alias("gatehouse.run precommit"),
      prepush: Gatehouse.GateSlot.alias("gatehouse.run prepush", heavy: true)

  A slot is a listening loopback port the command's process holds, so the
  kernel frees it when the process dies. The slots are the ports from
  `GATEHOUSE_HEAVY_PORT` (47047) less 100 downwards. A record beside each
  port names its holder for a waiter to print; the port alone decides.
  The light slots are the two ports below those.
  """

  @port 47_047
  @below 100
  @gib 1024 * 1024 * 1024
  @per_slot 6
  @slot_env "GATEHOUSE_GATE_SLOT"
  @count_env "GATEHOUSE_GATE_SLOTS"
  @heavy_env "GATEHOUSE_HEAVY_RUN"
  @retry_ms 500
  @light_slots 2

  @doc """
  An alias function running `command` (a task and its arguments) under a
  slot, with the alias's own arguments appended. `heavy: true` takes only
  the pool's first slots, all but one when it holds two or more.
  `light: true` is for a command that runs no test suite and compiles little
  (`openspec.check`): it takes one of #{@light_slots} slots of its own, so it
  never queues behind a heavy gate run.
  """
  @spec alias(String.t(), keyword()) :: ([String.t()] -> term())
  def alias(command, opts \\ []) do
    [task | args] = String.split(command)

    fn more ->
      label = Enum.join(["mix", command | more], " ")
      hold(label, fn -> Mix.Task.run(task, args ++ more) end, opts)
    end
  end

  @doc "Runs `fun` holding a slot; at once and with none inside a holder or a heavy run."
  @spec hold(String.t(), (-> result), keyword()) :: result when result: term()
  def hold(label, fun, opts \\ []) do
    if inside?() do
      fun.()
    else
      case take(label, kind(opts), false) do
        {:ok, socket, port} -> held(socket, port, label, fun)
        :unbound -> fun.()
      end
    end
  end

  @doc """
  The pool size: `setting` (`GATEHOUSE_GATE_SLOTS`) when a positive integer,
  else the larger of 1 and the smaller of `cores` over 4 and `free` bytes over
  #{@per_slot} GiB; `cores` alone when `free` is unknown.
  """
  @spec count(pos_integer(), non_neg_integer() | nil, String.t() | nil) :: pos_integer()
  def count(
        cores \\ System.schedulers_online(),
        free \\ free(),
        setting \\ System.get_env(@count_env)
      ) do
    case Integer.parse(setting || "") do
      {count, ""} when count > 0 -> count
      _ -> max(1, min(div(cores, 4), if(free, do: div(free, @per_slot * @gib), else: cores)))
    end
  end

  defp held(socket, port, label, fun) do
    token = "#{port}:#{System.pid()}-#{System.os_time()}"
    write_record(port, token, label)
    System.put_env(@slot_env, token)

    try do
      fun.()
    after
      System.delete_env(@slot_env)
      File.rm(record_path(port))
      :gen_tcp.close(socket)
    end
  end

  defp take(label, kind, noted?) do
    ports = ports(kind)

    case Enum.reduce_while(ports, :held, &bind/2) do
      :held ->
        unless noted?, do: IO.puts(:stderr, waiting(label, ports))
        Process.sleep(@retry_ms)
        take(label, kind, true)

      {:error, port, reason} ->
        IO.puts(
          :stderr,
          "gate slot: cannot bind port #{port} (#{:inet.format_error(reason)}); #{label} runs without a slot"
        )

        :unbound

      taken ->
        taken
    end
  end

  defp bind(port, :held) do
    case listen(port) do
      {:ok, socket} -> {:halt, {:ok, socket, port}}
      {:error, :eaddrinuse} -> {:cont, :held}
      {:error, reason} -> {:halt, {:error, port, reason}}
    end
  end

  defp kind(opts) do
    cond do
      Keyword.get(opts, :light, false) -> :light
      Keyword.get(opts, :heavy, false) -> :heavy
      true -> :gate
    end
  end

  defp ports(:light), do: for(index <- 0..(@light_slots - 1), do: first() - @below - index)

  defp ports(kind) do
    count = count()
    usable = if kind == :heavy and count > 1, do: count - 1, else: count
    for index <- 0..(usable - 1), do: first() - index
  end

  defp waiting(label, ports) do
    holders = Enum.map_join(ports, "; ", &holder/1)
    "gate slot: #{label} waits, all #{length(ports)} held: #{holders}"
  end

  defp holder(port) do
    case read_record(port) do
      %{"label" => label, "pid" => pid, "dir" => dir} -> "#{label} (pid #{pid}, in #{dir})"
      _ -> "port #{port} with no record"
    end
  end

  defp inside? do
    System.get_env(@heavy_env, "") != "" or held_by_ancestor?(System.get_env(@slot_env))
  end

  defp held_by_ancestor?(nil), do: false

  defp held_by_ancestor?(token) do
    with [port, _] <- String.split(token, ":", parts: 2),
         {port, ""} <- Integer.parse(port),
         %{"token" => ^token} <- read_record(port),
         {:error, :eaddrinuse} <- listen(port) do
      true
    else
      {:ok, socket} ->
        :gen_tcp.close(socket)
        false

      _ ->
        false
    end
  end

  defp listen(port), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false, backlog: 1)

  defp first do
    case Integer.parse(System.get_env("GATEHOUSE_HEAVY_PORT", "")) do
      {port, ""} -> port - @below
      _ -> @port - @below
    end
  end

  defp free do
    case :os.type() do
      {:unix, :darwin} -> vm_stat()
      {:unix, :linux} -> mem_available()
      _ -> nil
    end
  end

  defp vm_stat do
    with path when is_binary(path) <- System.find_executable("vm_stat"),
         {out, 0} <- System.cmd(path, []),
         do: vm_stat_bytes(out),
         else: (_ -> nil)
  end

  @doc "Bytes macOS can hand out: free, inactive, speculative and purgeable pages in `vm_stat` output."
  @spec vm_stat_bytes(String.t()) :: non_neg_integer() | nil
  def vm_stat_bytes(out) do
    with [_, size] <- Regex.run(~r/page size of (\d+) bytes/, out) do
      pages =
        for name <- ["Pages free", "Pages inactive", "Pages speculative", "Pages purgeable"],
            [_, n] <- [Regex.run(~r/#{name}:\s+(\d+)/, out)],
            do: String.to_integer(n)

      Enum.sum(pages) * String.to_integer(size)
    else
      _ -> nil
    end
  end

  defp mem_available do
    with {:ok, text} <- File.read("/proc/meminfo"),
         [_, kb] <- Regex.run(~r/^MemAvailable:\s+(\d+) kB/m, text),
         do: String.to_integer(kb) * 1024,
         else: (_ -> nil)
  end

  defp write_record(port, token, label) do
    path = record_path(port)
    File.mkdir_p!(Path.dirname(path))
    record = %{token: token, label: label, pid: System.pid(), dir: File.cwd!()}
    temporary = "#{path}.#{System.pid()}"
    File.write!(temporary, JSON.encode!(record))
    File.rename!(temporary, path)
  end

  defp read_record(port) do
    with {:ok, text} <- File.read(record_path(port)),
         {:ok, record} <- JSON.decode(text) do
      record
    else
      _ -> nil
    end
  end

  defp record_path(port) do
    state = System.get_env("XDG_STATE_HOME") || Path.join(System.user_home!(), ".local/state")
    Path.join(state, "gatehouse/gate-#{port}")
  end
end
