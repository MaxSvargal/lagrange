defmodule Gatehouse.GateSlot do
  @moduledoc """
  Gate runs on one machine take a slot from one pool (`testing/FR-1181`),
  before Mix compiles anything for them. A project's `mix.exs` loads this
  file before its dependencies compile and wraps its gate aliases:

      Code.require_file(
        Path.join(
          System.get_env("LAGRANGE_PATH") || "deps/lagrange",
          "packages/gatehouse/priv/mix/gate_slot.exs"
        ),
        __DIR__
      )
      # in aliases/0:
      precommit: Gatehouse.GateSlot.alias("gatehouse.run precommit"),
      prepush: Gatehouse.GateSlot.alias("gatehouse.run prepush", heavy: true)

  A slot is a listening loopback port the command's process holds, so the
  kernel frees it when the process dies. The slots are the ports from
  `GATEHOUSE_HEAVY_PORT` (47047) less 100 downwards. A record beside each
  port names its holder for a waiter to print; the port alone decides.
  The light slots are the two ports below those. A command stopped by
  `SIGTERM`, waiting or holding, exits 143, never 0.

  Waiters take a freed slot in the order they began to wait, among those
  that could use it (`testing/FR-1317`, `Gatehouse.GateSlot.Arrival`); a
  waiter tries again every `GATEHOUSE_GATE_SLOT_RETRY_MS` (500).

  A plain `mix precommit` (`gatehouse.run precommit` with no arguments) may
  run on the loop host instead (`testing/FR-1247`, `Gatehouse.GateSlot.Offload`).
  """

  alias Gatehouse.GateSlot.Arrival
  alias Gatehouse.GateSlot.Offload
  alias Gatehouse.GateSlot.Peak

  @port 47_047
  @below 100
  @gib 1024 * 1024 * 1024
  @per_slot 6
  @measured 5
  @least 3
  @slot_env "GATEHOUSE_GATE_SLOT"
  @count_env "GATEHOUSE_GATE_SLOTS"
  @gib_env "GATEHOUSE_GATE_SLOT_GIB"
  @heavy_env "GATEHOUSE_HEAVY_RUN"
  @retry_ms 500
  @retry_env "GATEHOUSE_GATE_SLOT_RETRY_MS"
  @unrecorded ":unrecorded"
  @light_slots 2
  @offloaded "gatehouse.run precommit"
  @local_env "GATEHOUSE_LOCAL_ONLY"

  @doc """
  An alias function running `command` (a task and its arguments) under a
  slot, with the alias's own arguments appended. `heavy: true` takes only
  the pool's first slots, all but one when it holds two or more.
  `light: true` is for a command that runs no test suite and compiles little
  (`openspec.check`): it takes one of #{@light_slots} slots of its own, so it
  never queues behind a heavy gate run. `#{@offloaded}` with no arguments of
  its own may move to the loop host (`offload: true`).
  """
  @spec alias(String.t(), keyword()) :: ([String.t()] -> term())
  def alias(command, opts \\ []) do
    [task | args] = String.split(command)

    fn more ->
      label = Enum.join(["mix", command | more], " ")

      opts =
        if command == @offloaded and more == [],
          do: Keyword.put_new(opts, :offload, true),
          else: opts

      gate = if task == "gatehouse.run" and args != [], do: hd(args), else: task

      if queued?(opts, more) do
        stoppable(label, fn -> Mix.Task.run("gatehouse.heavy", ["--", "mix", gate]) end)
      else
        hold(
          label,
          fn -> Mix.Task.run(task, args ++ more) end,
          Keyword.put_new(opts, :gate, gate)
        )
      end
    end
  end

  # A heavy alias with no arguments of its own goes through the heavy queue,
  # whose router places it (`gates/FR-069`); inside a held run, with arguments
  # or with `GATEHOUSE_LOCAL_ONLY=1` it keeps the local slot.
  defp queued?(opts, more),
    do:
      opts[:heavy] == true and more == [] and not inside?() and System.get_env(@local_env) != "1"

  @doc """
  Runs `fun` holding a slot; at once and with none inside a holder or a heavy
  run. With `offload: true` and a loop host, a run that waits past the
  offload wait, or meets a load above the cores, runs on the host instead and
  ends with its status (`Gatehouse.GateSlot.Offload`). A run that held a slot
  records its peak under `gate:` (the label by default, `Gatehouse.GateSlot.Peak`).
  """
  @spec hold(String.t(), (-> result), keyword()) :: result | :ok when result: term()
  def hold(label, fun, opts \\ []) do
    stoppable(label, fn ->
      if inside?() do
        fun.()
      else
        case moved(Offload.plan(opts), label) do
          {:ran, status} -> finish(status)
          offer -> local(label, fun, opts, offer)
        end
      end
    end)
  end

  # The BEAM's own SIGTERM handler stops with status 0, a pass for a gate
  # that waited or ran unfinished: it exits 143 instead.
  defp stoppable(label, fun) do
    case System.trap_signal(:sigterm, fn ->
           IO.puts(:stderr, "gate slot: #{label} stopped by SIGTERM; exiting 143")
           Arrival.leave(Arrival.current())
           System.halt(143)
         end) do
      {:ok, id} ->
        try do
          fun.()
        after
          System.untrap_signal(:sigterm, id)
        end

      {:error, :not_sup} ->
        fun.()
    end
  end

  # The run on the host when the load asks for it at once; else what the
  # wait may still offer, nothing once the one attempt was made.
  defp moved(nil, _label), do: nil

  defp moved(plan, label) do
    case Offload.loaded(plan, label) do
      nil -> {plan, System.monotonic_time(:millisecond)}
      why -> with :local <- Offload.run(plan, label, why, "takes a local slot"), do: nil
    end
  end

  defp local(label, fun, opts, offer) do
    gate = Keyword.get(opts, :gate, label)

    taken =
      try do
        take(label, {kind(opts), gate}, false, offer)
      after
        Arrival.leave(Arrival.current())
      end

    case taken do
      {:ok, socket, port} -> held(socket, port, label, fun, gate)
      :unbound -> fun.()
      {:ran, status} -> finish(status)
    end
  end

  defp finish(0), do: :ok
  defp finish(status), do: exit({:shutdown, status})

  @doc """
  The machine's CPUs this process may run on. Not the VM's schedulers: a VM
  started with `+S N:N` (an agent's or a gate's child) reads only its share.
  """
  @spec machine_cpus() :: pos_integer()
  def machine_cpus do
    Enum.find_value(
      [:logical_processors_available, :logical_processors_online, :logical_processors],
      System.schedulers_online(),
      fn key ->
        case :erlang.system_info(key) do
          count when is_integer(count) and count > 0 -> count
          _ -> nil
        end
      end
    )
  end

  @doc """
  The pool size: `setting` (`GATEHOUSE_GATE_SLOTS`) when a positive integer,
  else the larger of 1 and the smaller of `cores` over 4 and `free` bytes over
  `per_slot` GiB (`reservation/3`); `cores` alone when `free` is unknown.
  """
  @spec count(pos_integer(), non_neg_integer() | nil, String.t() | nil, number()) ::
          pos_integer()
  def count(
        cores \\ machine_cpus(),
        free \\ free(),
        setting \\ System.get_env(@count_env),
        per_slot \\ @per_slot
      ) do
    case Integer.parse(setting || "") do
      {count, ""} when count > 0 ->
        count

      _ ->
        max(1, min(div(cores, 4), if(free, do: div(free, round(per_slot * @gib)), else: cores)))
    end
  end

  @doc """
  The GiB one slot of `gate` reserves, and where it comes from
  (`testing/FR-1311`): `setting` (`#{@gib_env}`) when a positive number,
  `:set`; else 1.5 times the median peak of the gate's last #{@measured}
  `rows`, rounded up to 0.5 GiB, once #{@least} exist, `:measured`; else
  #{@per_slot}, `:default`.
  """
  @spec reservation(String.t(), [map()], String.t() | nil) ::
          {number(), :set | :measured | :default}
  def reservation(gate, rows \\ Peak.rows(), setting \\ System.get_env(@gib_env)) do
    peaks =
      for %{"gate" => ^gate, "peak" => peak} when is_integer(peak) and peak > 0 <- rows,
          do: peak

    case {positive(setting), Enum.take(peaks, -@measured)} do
      {gib, _peaks} when is_number(gib) -> {gib, :set}
      {nil, last} when length(last) >= @least -> {measured(last), :measured}
      _ -> {@per_slot, :default}
    end
  end

  defp positive(setting) do
    case Float.parse(setting || "") do
      {gib, ""} when gib > 0 -> whole(gib)
      _ -> nil
    end
  end

  # 1.5 times the median in whole half GiBs, over twice the median so an even
  # count stays in integers.
  defp measured(peaks) do
    sorted = Enum.sort(peaks)
    middle = div(length(sorted), 2)

    twice =
      if rem(length(sorted), 2) == 1,
        do: 2 * Enum.at(sorted, middle),
        else: Enum.at(sorted, middle - 1) + Enum.at(sorted, middle)

    whole(div(3 * twice + 2 * @gib - 1, 2 * @gib) / 2)
  end

  defp whole(gib) when gib == trunc(gib), do: trunc(gib)
  defp whole(gib), do: gib

  defp held(socket, port, label, fun, gate) do
    token = write_record(port, "#{port}:#{System.pid()}-#{System.os_time()}", label)
    System.put_env(@slot_env, token)
    peak = Peak.start(gate)

    try do
      result = fun.()
      Peak.stop(peak, 0)
      result
    catch
      kind, reason ->
        Peak.stop(peak, status(kind, reason))
        :erlang.raise(kind, reason, __STACKTRACE__)
    after
      System.delete_env(@slot_env)
      File.rm(record_path(port))
      :gen_tcp.close(socket)
    end
  end

  # The exit status a run ends with when `fun` stops by `kind` and `reason`.
  defp status(:exit, {:shutdown, status}) when is_integer(status), do: status
  defp status(:exit, reason) when reason in [:normal, :shutdown], do: 0
  defp status(_kind, _reason), do: 1

  # A run that binds on its first walk takes no ticket; every port an older
  # live waiter may take stays its own (`testing/FR-1317`).
  defp take(label, {kind, _gate} = pool, noted?, offer, ticket \\ nil) do
    {ports, size} = ports(pool)
    dir = Arrival.dir(kind, hd(ports))
    ticket = Arrival.claim(ticket, ports)

    open = ports -- Arrival.claimed(dir, ticket)
    over = if kind == :light, do: nil, else: Offload.over(ports)

    case if(over, do: :held, else: Enum.reduce_while(open, :held, &bind/2)) do
      :held ->
        ticket = ticket || Arrival.join(dir, label, ports)
        unless noted?, do: IO.puts(:stderr, over_line(label, over) || waiting(label, ports, size))

        case offered(offer, label, ticket) do
          {:ran, _status} = ran ->
            ran

          offer ->
            Process.sleep(retry_ms())
            take(label, pool, true, offer, ticket)
        end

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

  # The host's run once the wait passed; nil after the one attempt fell back,
  # with the ticket back in its place.
  defp offered(nil, _label, _ticket), do: nil

  defp offered({plan, since} = offer, label, ticket) do
    case Offload.waited(plan, label, System.monotonic_time(:millisecond) - since) do
      nil ->
        offer

      why ->
        Arrival.leave(ticket)

        with :local <- Offload.run(plan, label, why, "waits for a local slot") do
          Arrival.rejoin(ticket)
          nil
        end
    end
  end

  defp retry_ms do
    case Integer.parse(System.get_env(@retry_env, "")) do
      {ms, ""} when ms > 0 -> ms
      _ -> @retry_ms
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

  # The ports a run of `kind` may take, and the reservation they were counted with.
  defp ports({:light, _gate}),
    do: {for(index <- 0..(@light_slots - 1), do: first() - @below - index), nil}

  defp ports({kind, gate}) do
    {gib, _source} = size = reservation(gate)
    count = count(machine_cpus(), free(), System.get_env(@count_env), gib)
    usable = if kind == :heavy and count > 1, do: count - 1, else: count
    {for(index <- 0..(usable - 1), do: first() - index), size}
  end

  defp over_line(_label, nil), do: nil

  defp over_line(label, over),
    do: "gate slot: #{label} waits: #{over}, and a slot of the pool is held"

  defp waiting(label, ports, size) do
    holders = Enum.map_join(ports, "; ", &holder/1)
    "gate slot: #{label} waits, all #{length(ports)} held: #{holders}#{reserved(size)}"
  end

  defp reserved(nil), do: ""
  defp reserved({gib, source}), do: " - #{gib} GiB a slot (#{source})"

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
    with [port, held] <- String.split(token, ":", parts: 2),
         {port, ""} <- Integer.parse(port),
         true <- holds?(port, token, held),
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

  # The record names the token, or, where none could be written, the
  # token's holder still lives.
  defp holds?(port, token, held) do
    case String.split(held, ["-", @unrecorded]) do
      [pid, _time, ""] -> Arrival.alive?(pid)
      _ -> match?(%{"token" => ^token}, read_record(port))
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

  # The token the holder's children get: marked when no record could be written.
  defp write_record(port, token, label) do
    path = record_path(port)
    record = %{token: token, label: label, pid: System.pid(), dir: File.cwd!()}
    temporary = "#{path}.#{System.pid()}"

    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(temporary, JSON.encode!(record)),
         :ok <- File.rename(temporary, path) do
      token
    else
      _ -> token <> @unrecorded
    end
  end

  defp read_record(port) do
    with {:ok, text} <- File.read(record_path(port)),
         {:ok, record} <- JSON.decode(text) do
      record
    else
      _ -> nil
    end
  end

  defp record_path(port), do: state_path("gate-#{port}")

  @doc "`name` in this machine's gatehouse state directory."
  @spec state_path(String.t()) :: Path.t()
  def state_path(name) do
    state = System.get_env("XDG_STATE_HOME") || Path.join(System.user_home!(), ".local/state")
    Path.join([state, "gatehouse", name])
  end
end

defmodule Gatehouse.GateSlot.Arrival do
  @moduledoc """
  The order gate runs began to wait for a gate slot in (`testing/FR-1317`).
  The shape of `Gatehouse.HeavyRun.Arrival` (`testing/FR-1277`), copied
  because nothing compiled loads before a gate's dependencies compile: keep
  the two in step. A waiter's ticket is a file named for its arrival time and
  OS pid, in a directory beside the slot records of its pool, holding the
  ports the waiter may take and its label. A waiter binds a port only while
  no older ticket of a live process holds that port; a ticket whose process
  is gone is dropped by the next waiter that reads it. Where the directory
  cannot be written, a waiter says so once and waits unordered.
  """

  @key {__MODULE__, :ticket}

  @type ticket ::
          %{dir: Path.t(), name: String.t(), label: String.t(), ports: [pos_integer()]}
          | :unordered
          | nil

  @doc "The ticket directory of the pool whose first port is `first`."
  @spec dir(:light | :gate | :heavy, pos_integer()) :: Path.t()
  def dir(:light, first), do: Gatehouse.GateSlot.state_path("gate-arrivals-light-#{first}")
  def dir(_kind, first), do: Gatehouse.GateSlot.state_path("gate-arrivals-#{first}")

  @doc "Takes a ticket in `dir` for `label`, which may take `ports`, now."
  @spec join(Path.t(), String.t(), [pos_integer()]) :: ticket()
  def join(dir, label, ports) do
    ticket = %{
      dir: dir,
      name: "#{System.os_time(:microsecond)}-#{System.pid()}",
      label: label,
      ports: ports
    }

    case write(ticket) do
      :ok ->
        :persistent_term.put(@key, ticket)
        ticket

      {:error, reason} ->
        IO.puts(
          :stderr,
          "gate slot: cannot order waiters in #{dir} (#{:file.format_error(reason)}); " <>
            "#{label} waits for a slot unordered"
        )

        :unordered
    end
  end

  @doc "Puts `ticket` back in its place, after a loop host run fell back."
  @spec rejoin(ticket()) :: :ok
  def rejoin(%{} = ticket) do
    with :ok <- write(ticket), do: :persistent_term.put(@key, ticket)
    :ok
  end

  def rejoin(_none), do: :ok

  @doc "`ticket`, naming `ports` from now on."
  @spec claim(ticket(), [pos_integer()]) :: ticket()
  def claim(%{ports: ports} = ticket, ports), do: ticket

  def claim(%{} = ticket, ports) do
    ticket = %{ticket | ports: ports}
    rejoin(ticket)
    ticket
  end

  def claim(none, _ports), do: none

  @doc "The ports older live tickets in `dir` hold: all live tickets' before a run has one."
  @spec claimed(Path.t(), ticket()) :: [pos_integer()]
  def claimed(_dir, :unordered), do: []

  def claimed(dir, ticket) do
    names = names(dir)
    older = if ticket, do: Enum.take_while(names, &(&1 != ticket.name)), else: names

    for name <- older,
        ports = ports(dir, name),
        ports != [] and live(dir, name),
        port <- ports,
        uniq: true,
        do: port
  end

  @doc "Gives the ticket up: once its run has a slot, runs elsewhere or stops."
  @spec leave(ticket()) :: :ok
  def leave(%{dir: dir, name: name}) do
    File.rm(Path.join(dir, name))
    File.rmdir(dir)
    :persistent_term.erase(@key)
    :ok
  end

  def leave(_none), do: :ok

  @doc "This process's ticket, nil without one."
  @spec current() :: ticket()
  def current, do: :persistent_term.get(@key, nil)

  @doc "Whether OS process `pid` lives."
  @spec alive?(String.t()) :: boolean()
  def alive?(pid) do
    case System.cmd("ps", ["-o", "stat=", "-p", pid], stderr_to_stdout: true) do
      {state, 0} -> not String.starts_with?(String.trim(state), "Z")
      _ -> false
    end
  end

  # The directory goes with its last ticket, so a concurrent removal may
  # take it between its creation and the write: once more.
  defp write(ticket, again \\ true) do
    path = Path.join(ticket.dir, ticket.name)
    temporary = Path.join(ticket.dir, "." <> ticket.name)

    with :ok <- File.mkdir_p(ticket.dir),
         :ok <- File.write(temporary, Enum.join(ticket.ports, " ") <> "\n" <> ticket.label),
         :ok <- File.rename(temporary, path) do
      :ok
    else
      {:error, :enoent} when again -> write(ticket, false)
      error -> error
    end
  end

  defp ports(dir, name) do
    with {:ok, text} <- File.read(Path.join(dir, name)),
         [line | _] <- String.split(text, "\n", parts: 2) do
      for word <- String.split(line), {port, ""} <- [Integer.parse(word)], do: port
    else
      _ -> []
    end
  end

  defp live(dir, name) do
    [_time, pid] = String.split(name, "-", parts: 2)
    alive = alive?(pid)
    unless alive, do: File.rm(Path.join(dir, name))
    alive
  end

  defp names(dir) do
    case File.ls(dir) do
      {:ok, names} -> names |> Enum.filter(&(&1 =~ ~r/^\d+-\d+$/)) |> Enum.sort_by(&key/1)
      {:error, _} -> []
    end
  end

  defp key(name) do
    [time, pid] = String.split(name, "-", parts: 2)
    {String.to_integer(time), String.to_integer(pid)}
  end
end

defmodule Gatehouse.GateSlot.Peak do
  @moduledoc """
  The peak resident memory of a gate run's process tree (`testing/FR-1310`):
  the gate's process and every process it started, summed from `ps` every
  2 s while the run holds its slot. A run that ends with
  exit 0 or 1 appends one row (gate, wall seconds, peak bytes) to `gate-peaks`
  beside the slot records, which keeps the last 50 rows of each gate.
  """

  @sample_ms 2_000
  @kept 50
  @stop_ms 5_000

  @type t :: %{gate: String.t(), sampler: pid(), started: integer()}

  @doc "Starts sampling the tree of this OS process for `gate`."
  @spec start(String.t()) :: t()
  def start(gate) do
    root = System.pid()

    %{
      gate: gate,
      sampler: spawn(fn -> sample(root, 0) end),
      started: System.monotonic_time(:millisecond)
    }
  end

  @doc "Stops sampling; a run ending with `status` 0 or 1 appends its row."
  @spec stop(t(), non_neg_integer()) :: :ok
  def stop(%{sampler: sampler} = run, status) do
    ref = make_ref()
    send(sampler, {:stop, self(), ref})

    receive do
      {^ref, peak} when status in [0, 1] and peak > 0 -> append(row(run, peak))
      {^ref, _peak} -> :ok
    after
      @stop_ms ->
        Process.exit(sampler, :kill)
        :ok
    end
  end

  @doc "This machine's rows, oldest first."
  @spec rows() :: [map()]
  def rows do
    with {:ok, text} <- File.read(path()) do
      for line <- String.split(text, "\n", trim: true), {:ok, row} <- [JSON.decode(line)], do: row
    else
      _ -> []
    end
  end

  defp sample(root, peak) do
    peak = max(peak, tree_bytes(root))

    receive do
      {:stop, from, ref} -> send(from, {ref, peak})
    after
      @sample_ms -> sample(root, peak)
    end
  end

  defp tree_bytes(root) do
    case System.cmd("ps", ["-A", "-o", "pid=,ppid=,rss="]) do
      {out, 0} -> out |> processes() |> tree_kib(root) |> Kernel.*(1024)
      _ -> 0
    end
  rescue
    _ -> 0
  end

  defp processes(ps) do
    for line <- String.split(ps, "\n", trim: true),
        [pid, ppid, rss] <- [String.split(line)],
        {kib, ""} <- [Integer.parse(rss)],
        do: {pid, ppid, kib}
  end

  defp tree_kib(processes, root) do
    children = Enum.group_by(processes, &elem(&1, 1))
    kib = Map.new(processes, fn {pid, _ppid, kib} -> {pid, kib} end)
    root |> tree(children) |> Enum.map(&Map.get(kib, &1, 0)) |> Enum.sum()
  end

  defp tree(pid, children),
    do: [pid | Enum.flat_map(Map.get(children, pid, []), &tree(elem(&1, 0), children))]

  defp row(run, peak) do
    %{
      gate: run.gate,
      wall_s: round((System.monotonic_time(:millisecond) - run.started) / 1000),
      peak: peak,
      pid: System.pid(),
      at: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    }
  end

  # The whole file is rewritten through a rename, so a reader never meets half a row.
  defp append(row) do
    path = path()
    temporary = "#{path}.#{System.pid()}"
    rows = keep(rows() ++ [row |> JSON.encode!() |> JSON.decode!()])

    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(temporary, Enum.map_join(rows, &(JSON.encode!(&1) <> "\n"))),
         :ok <- File.rename(temporary, path) do
      :ok
    else
      _ -> :ok
    end
  end

  defp keep(rows) do
    counts = Enum.frequencies_by(rows, & &1["gate"])

    {kept, _left} =
      Enum.flat_map_reduce(rows, counts, fn row, left ->
        count = left[row["gate"]]
        {if(count <= @kept, do: [row], else: []), Map.put(left, row["gate"], count - 1)}
      end)

    kept
  end

  defp path, do: Gatehouse.GateSlot.state_path("gate-peaks")
end

defmodule Gatehouse.GateSlot.Offload do
  @moduledoc """
  Moves a lane's `mix precommit` to the loop host (`testing/FR-1247`): once it
  has waited `tests: [offload_wait:]` seconds (60) for a local gate slot, or
  finds the five-minute load above the cores, it commits its working tree
  outside every branch and the stash stack, bundles that commit over the
  newest base the host's mirror holds, and pipes the bundle to
  `ssh HOST lagrange-lane-gate REPO` (`deployment/FR-370`) with the
  `handback:` host. A run the host starts ends with the host's status, and a
  pass is recorded as the tree's precommit verdict; a host that refuses or
  does not answer gets one line, and the run stays local. A started run whose
  `ssh` exits 255 lost its host: one line names it, and no pass is recorded
  (`testing/FR-1405`).
  `GATEHOUSE_LOCAL_ONLY=1` keeps every run local.
  """

  @wait_s 60
  @local_env "GATEHOUSE_LOCAL_ONLY"
  @busy 75
  @silent 255
  @started "lane-gate: seat "
  # A host that stops answering ends the call within a minute, and the host
  # sees its session close (`testing/FR-1405`).
  @ssh "-o BatchMode=yes -o ConnectTimeout=10 " <>
         "-o ServerAliveInterval=15 -o ServerAliveCountMax=4"
  @identity [
    {"GIT_AUTHOR_NAME", "gatehouse"},
    {"GIT_AUTHOR_EMAIL", "gatehouse@localhost"},
    {"GIT_COMMITTER_NAME", "gatehouse"},
    {"GIT_COMMITTER_EMAIL", "gatehouse@localhost"}
  ]

  @type plan :: %{
          host: String.t(),
          repo: String.t(),
          remote: String.t(),
          wait_ms: non_neg_integer(),
          load: (-> float() | nil),
          cores: pos_integer(),
          ceiling: float()
        }

  @doc """
  What an offload needs, from `.gatehouse.exs` in the working directory; nil
  without `offload: true`, with `GATEHOUSE_LOCAL_ONLY=1`, or without a seat
  (`gates/FR-068`): `handback: [seat: NAME]`, else the seat whose `repo:` is
  the `handback:`'s `repo:`, else its `host:`. The seats are those
  `Gatehouse.HeavyRun.Remote.seats/1` reads, read here because this file
  runs before the dependencies compile. `load:` and `cores:` replace the
  machine's readers.
  """
  @spec plan(keyword()) :: plan() | nil
  def plan(opts) do
    with true <- Keyword.get(opts, :offload, false),
         false <- System.get_env(@local_env) == "1",
         config when is_list(config) <- config(),
         handback when is_list(handback) <- config[:handback],
         %{host: host, repo: repo, remote: remote} <- seat(config, handback) do
      cores = Keyword.get(opts, :cores, cpus())

      %{
        host: host,
        repo: repo,
        remote: remote,
        wait_ms: wait(config[:tests]) * 1000,
        load: Keyword.get(opts, :load, &load/0),
        cores: cores,
        ceiling: per_cpu(config) * cores
      }
    else
      _ -> nil
    end
  end

  defp seat(config, handback) do
    seats = seats(config, handback)

    case handback[:seat] do
      name when is_binary(name) and name != "" ->
        with nil <- Enum.find(seats, &(&1.name == name)) do
          IO.puts(
            :stderr,
            "gate slot: seat `#{name}` is in neither the seats file nor .gatehouse.exs; " <>
              "the run stays on this machine"
          )

          nil
        end

      _ ->
        repo = handback[:repo]
        host = handback[:host]
        found = (is_binary(repo) and repo != "") && Enum.find(seats, &(&1.repo == repo))
        chosen = found || Enum.find(seats, &(&1.host == host))
        if chosen && chosen.host == host, do: report_address(chosen)
        chosen
    end
  end

  defp report_address(%{host: host, repo: repo, remote: remote}) do
    if address?(host) do
      IO.puts(
        :stderr,
        "gate slot: .gatehouse.exs holds the address #{host}; write the seat in " <>
          "~/.config/lagrange/heavy-seats.exs as " <>
          ~s|{"#{repo}", [loop: [host: "#{host}", remote: "#{remote}"]]}| <>
          ~s| and use `handback: [seat: "loop"]`|
      )
    end
  end

  defp address?(host) do
    host
    |> String.split("@")
    |> List.last()
    |> String.to_charlist()
    |> :inet.parse_address()
    |> elem(0) == :ok
  end

  defp seats(config, handback) do
    own =
      case config |> Keyword.get(:heavy, []) |> Keyword.get(:seats) do
        rows when is_list(rows) ->
          for {name, row} <- rows, seat = seat_row(to_string(name), row, handback), do: seat

        _ ->
          List.wrap(seat_row(handback[:host], handback, handback))
      end

    Enum.uniq_by(own ++ file_seats(), & &1.name)
  end

  defp file_seats do
    file = System.get_env("GATEHOUSE_HEAVY_SEATS") || seats_file()
    repo = checkout(File.cwd!())

    with true <- File.regular?(file),
         {rows, _} when is_list(rows) <- Code.eval_file(file),
         seats when is_list(seats) <-
           Enum.find_value(rows, fn {k, v} -> if to_string(k) == repo, do: v end) do
      for {name, row} <- seats,
          seat = seat_row(to_string(name), Keyword.put_new(row, :repo, repo), []),
          do: seat
    else
      _ -> []
    end
  rescue
    _ -> []
  end

  defp seats_file do
    host = "/etc/lagrange/heavy-seats.exs"

    config =
      case System.get_env("XDG_CONFIG_HOME") do
        home when home in [nil, ""] -> Path.join(System.user_home!(), ".config")
        home -> home
      end

    if File.regular?(host), do: host, else: Path.join(config, "lagrange/heavy-seats.exs")
  end

  defp checkout(root) do
    case File.read(Path.join(root, ".git")) do
      {:ok, "gitdir: " <> gitdir} ->
        case String.split(String.trim(gitdir), "/.git/worktrees/") do
          [main, _] -> Path.basename(main)
          _ -> Path.basename(root)
        end

      _ ->
        Path.basename(root)
    end
  end

  defp seat_row(name, row, handback) when is_binary(name) and name != "" do
    host = row[:host] || name
    repo = row[:repo] || handback[:repo] || basename(handback[:path])

    if is_binary(repo) and repo != "",
      do: %{name: name, host: host, repo: repo, remote: row[:remote] || "server"}
  end

  defp seat_row(_name, _row, _handback), do: nil

  @doc "The reason to move now, before any slot is taken: the load over the ceiling, else nil."
  @spec loaded(plan() | nil, String.t()) :: String.t() | nil
  def loaded(nil, _label), do: nil

  def loaded(plan, label) do
    case plan.load.() do
      load when is_number(load) and load >= plan.ceiling ->
        "gate slot: #{label} moves to #{plan.host}: the five-minute load " <>
          "#{number(load)} is over the ceiling #{number(plan.ceiling)} of #{plan.cores} CPUs"

      _ ->
        nil
    end
  end

  @doc "The reason to move after `waited_ms` without a slot, else nil."
  @spec waited(plan() | nil, String.t(), non_neg_integer()) :: String.t() | nil
  def waited(%{wait_ms: wait} = plan, label, waited_ms) when waited_ms >= wait,
    do:
      "gate slot: #{label} moves to #{plan.host} after waiting #{div(waited_ms, 1000)} s for a local slot"

  def waited(_plan, _label, _waited_ms), do: nil

  @doc """
  Runs the gate on the host for `why`: `{:ran, status}` once the host started
  it, else `:local` after one line naming the reason; a tree that already
  passed stays local without a word.
  """
  @spec run(plan(), String.t(), String.t(), String.t()) :: {:ran, non_neg_integer()} | :local
  def run(plan, label, why, then) do
    with {:ok, tree, commit} <- snapshot(),
         false <- passed?(tree) do
      IO.puts(:stderr, why)
      send_tree(plan, label, then, tree, commit)
    else
      true -> :local
      {:error, reason} -> local(plan, label, then, reason)
    end
  end

  defp send_tree(plan, label, then, tree, commit) do
    with {:ok, base} <- base(plan.remote),
         {:ok, args, bundle} <- sent(base, commit) do
      try do
        case ssh(plan, args, bundle) do
          # `ssh` exits 255 for its own failure: the host may still be running
          # the gate, but this end cannot know how it ends (`testing/FR-1405`).
          {:started, _host_tree, @silent} ->
            IO.puts(
              :stderr,
              "gate slot: #{plan.host} lost the connection after the run started " <>
                "(ssh exit #{@silent}); no pass is recorded for tree #{tree}"
            )

            {:ran, @silent}

          {:started, host_tree, status} ->
            if status == 0, do: record(plan.host, tree, host_tree)
            {:ran, status}

          {:refused, reason} ->
            local(plan, label, then, reason)
        end
      after
        if bundle != "/dev/null", do: File.rm(bundle)
      end
    else
      {:error, reason} -> local(plan, label, then, reason)
    end
  end

  # A commit the mirror holds goes by name with no bundle (`coding-loop/FR-770`).
  defp sent(base, commit) do
    case held(base, commit) do
      nil -> with {:ok, bundle} <- bundle(base, commit), do: {:ok, [], bundle}
      sha -> {:ok, ["precommit", "--commit=" <> sha], "/dev/null"}
    end
  end

  # The commit of `commit`'s tree that `base` reaches, so the mirror holds it:
  # `commit` itself, else the parent a snapshot of an unchanged tree sits on; nil
  # when the tree has to travel as a bundle (`coding-loop/FR-770`).
  @doc false
  def held(base, commit) do
    parent = unchanged_parent(commit)

    cond do
      ancestor?(commit, base) -> commit
      parent != nil and ancestor?(parent, base) -> parent
      true -> nil
    end
  end

  defp ancestor?(commit, base),
    do: match?({:ok, _}, git(["merge-base", "--is-ancestor", commit, base]))

  defp unchanged_parent(commit) do
    with {:ok, parent} <- git(["rev-parse", "--verify", "-q", commit <> "^1"]),
         {:ok, trees} <- git(["rev-parse", commit <> "^{tree}", parent <> "^{tree}"]),
         [tree, tree] <- String.split(trees, "\n", trim: true) do
      parent
    else
      _ -> nil
    end
  end

  defp local(plan, label, then, reason) do
    IO.puts(:stderr, "gate slot: #{plan.host} #{reason}; #{label} #{then}")
    :local
  end

  # The working tree as `Gatehouse.Gates.tree_hash/1` keys it (tracked and
  # untracked files, no ignored ones), committed on HEAD through a copy of
  # the index, so the branch, the index and the stash stack stay as they are.
  @doc false
  def snapshot do
    with {:ok, index} <- git(~w(rev-parse --path-format=absolute --git-path index)),
         {:ok, head} <- git(~w(rev-parse --verify -q HEAD^{commit})) do
      copy =
        Path.join(
          System.tmp_dir!(),
          "gate-slot-index-#{System.pid()}-#{System.unique_integer([:positive])}"
        )

      try do
        if File.exists?(index), do: File.cp!(index, copy)
        env = [{"GIT_INDEX_FILE", copy}]

        with {:ok, _} <- git(~w(add -A), env),
             {:ok, tree} <- git(["write-tree"], env),
             {:ok, commit} <-
               git(
                 ["commit-tree", tree, "-p", head, "-m", "gatehouse: precommit tree"],
                 @identity
               ) do
          {:ok, tree, commit}
        end
      after
        File.rm(copy)
      end
    else
      _ -> {:error, "is not asked: the working tree has no commit to build on"}
    end
  end

  # The newest commit of HEAD's history that a branch of the host's mirror holds.
  @doc false
  def base(remote) do
    with {:ok, out} <- git(["ls-remote", "--heads", remote]),
         [_ | _] = shas <- present(out),
         {:ok, base} <- git(["merge-base", "HEAD" | shas]) do
      {:ok, base}
    else
      _ ->
        {:error, "is not asked: its mirror (#{remote}) holds no commit of this branch's history"}
    end
  end

  defp present(ls_remote) do
    shas =
      for line <- String.split(ls_remote, "\n", trim: true),
          do: line |> String.split("\t") |> hd()

    list = temp("gate-slot-heads")
    File.write!(list, Enum.join(shas, "\n") <> "\n")

    try do
      case System.cmd("sh", ["-c", ~S(exec git cat-file --batch-check < "$0"), list],
             stderr_to_stdout: true
           ) do
        {out, 0} ->
          for line <- String.split(out, "\n", trim: true),
              [sha, "commit" | _] <- [String.split(line)],
              do: sha

        _ ->
          []
      end
    after
      File.rm(list)
    end
  end

  # A bundle of `commit` over `base`, through a ref no one else names and that
  # is gone again once the bundle is written. A `commit` the base already
  # holds, a lane with nothing over it, goes over its own parents instead,
  # which the mirror holds too (`coding-loop/FR-723`): git refuses an empty
  # bundle.
  @doc false
  def bundle(base, commit) do
    ref = "refs/gatehouse/lane-gate/#{System.pid()}-#{System.unique_integer([:positive])}"
    file = temp("gate-slot-bundle")

    try do
      with {:ok, _} <- git(["update-ref", ref, commit]),
           {:ok, over} <- over(base, commit),
           {:ok, _} <- git(["bundle", "create", "-q", file, ref, "--not" | over]) do
        {:ok, file}
      else
        {:error, out} ->
          File.rm(file)
          {:error, "is not asked: the bundle failed (#{out})"}
      end
    after
      git(["update-ref", "-d", ref])
    end
  end

  # The commits the bundle goes over: `base`, or the parents of a `commit`
  # that `base` already reaches; a root commit has none to go over.
  defp over(base, commit) do
    case git(["merge-base", "--is-ancestor", commit, base]) do
      {:ok, _} ->
        case git(["rev-parse", commit <> "^@"]) do
          {:ok, ""} -> {:error, "#{commit} is a root commit the mirror already holds"}
          {:ok, parents} -> {:ok, String.split(parents, "\n", trim: true)}
          error -> error
        end

      {:error, _} ->
        {:ok, [base]}
    end
  end

  # Streams the host's lines once it started the gate; `{:refused, reason}` if
  # it never did.
  defp ssh(plan, args, bundle) do
    port =
      Port.open({:spawn_executable, System.find_executable("sh")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 65_536},
        args:
          [
            "-c",
            ~S(h="$0" r="$1" f="$2"; shift 2; exec ssh ) <>
              @ssh <> ~S( "$h" lagrange-lane-gate "$r" "$@" < "$f"),
            plan.host,
            plan.repo,
            bundle
          ] ++ args
      ])

    listen(port, nil, [], "")
  end

  defp listen(port, tree, before, partial) do
    receive do
      {^port, {:data, {:noeol, part}}} ->
        listen(port, tree, before, partial <> part)

      {^port, {:data, {:eol, part}}} ->
        line = partial <> part

        cond do
          tree != nil ->
            IO.puts(line)
            listen(port, tree, before, "")

          String.starts_with?(line, @started) ->
            IO.puts(line)
            listen(port, started_tree(line), before, "")

          true ->
            listen(port, nil, [line | before], "")
        end

      {^port, {:exit_status, status}} when tree != nil ->
        {:started, tree, status}

      {^port, {:exit_status, status}} ->
        {:refused, refusal(status, Enum.find(before, &(String.trim(&1) != "")))}
    end
  end

  defp started_tree(line) do
    case Regex.run(~r/ runs tree ([0-9a-f]+)/, line) do
      [_, tree] -> tree
      _ -> ""
    end
  end

  defp refusal(@busy, said), do: "has no free lane-gate seat (#{said || "exit 75"})"
  defp refusal(@silent, said), do: "does not answer (#{said || "ssh exit 255"})"
  defp refusal(status, said), do: "refused the run (exit #{status}#{if said, do: ": " <> said})"

  # The last precommit verdict on `tree` is a pass, as `Gatehouse.Verdicts.fetch/3` reads it.
  defp passed?(tree) do
    verdicts()
    |> Enum.filter(&(&1["tree"] == tree and &1["gate"] == "precommit"))
    |> List.last()
    |> case do
      %{"status" => "ok"} -> true
      _ -> false
    end
  end

  # The host's pass is the tree's precommit verdict (`testing/FR-1033`), the
  # row `mix precommit` reads before it runs a step, when the host checked the
  # tree this run sent.
  defp record(host, tree, tree) do
    with {:ok, path} <- verdict_path() do
      at = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      row = %{tree: tree, gate: "precommit", status: "ok", failed: [], from: host, at: at}
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, JSON.encode!(row) <> "\n", [:append])
      IO.puts("precommit: passed on #{host} for tree #{tree}")
    end
  end

  defp record(host, tree, other),
    do:
      IO.puts(
        :stderr,
        "gate slot: #{host} checked tree #{other}, not #{tree}; its pass is not recorded"
      )

  defp verdicts do
    with {:ok, path} <- verdict_path(),
         {:ok, text} <- File.read(path) do
      for line <- String.split(text, "\n", trim: true), {:ok, row} <- [JSON.decode(line)], do: row
    else
      _ -> []
    end
  end

  defp verdict_path do
    with {:ok, dir} <- git(~w(rev-parse --path-format=absolute --git-common-dir)),
         do: {:ok, Path.join([dir, "gatehouse", "verdicts.jsonl"])}
  end

  defp config do
    Code.eval_file(".gatehouse.exs") |> elem(0)
  rescue
    _ -> nil
  end

  defp wait(tests) when is_list(tests) do
    case tests[:offload_wait] do
      seconds when is_integer(seconds) and seconds >= 0 -> seconds
      _ -> @wait_s
    end
  end

  defp wait(_tests), do: @wait_s

  defp basename(path) when is_binary(path) and path != "", do: Path.basename(path)
  defp basename(_path), do: nil

  @doc """
  The five-minute load average (`testing/FR-1409`): the second figure of the
  load text, the only one when it holds one; nil where it cannot be read.
  """
  @spec load() :: float() | nil
  def load do
    text =
      case {System.get_env("GATEHOUSE_LOADAVG"), :os.type()} do
        {path, _} when is_binary(path) and path != "" -> File.read(path)
        {_, {:unix, :linux}} -> File.read("/proc/loadavg")
        {_, {:unix, :darwin}} -> sysctl()
        _ -> :error
      end

    figures =
      case text do
        {:ok, text} -> for word <- String.split(text), {load, ""} <- [Float.parse(word)], do: load
        _ -> []
      end

    case figures do
      [_one, five | _] -> five
      [one] -> one
      [] -> nil
    end
  end

  defp sysctl do
    case System.cmd("sysctl", ~w(-n vm.loadavg), stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      _ -> :error
    end
  rescue
    _ -> :error
  end

  @doc """
  Why the pool `ports` hands out no new slot now, while a slot of it is
  held: the five-minute load at or over the ceiling (`testing/FR-1348`,
  `testing/FR-1409`), else an aged heavy run of a queue of this account
  (`testing/FR-1408`), else nil. The ceiling is `heavy: [load_per_cpu:]`,
  else `GATEHOUSE_LOAD_PER_CPU`, else 1.5, times the CPUs, as
  `Gatehouse.HeavyRun.Seat` reads it; this file runs before compile and so
  keeps its own readers.
  """
  @spec over([pos_integer()]) :: String.t() | nil
  def over(ports) do
    ceiling = ceiling()
    load = load()

    reason =
      if is_number(load) and load >= ceiling,
        do: "load #{number(load)} over ceiling #{number(ceiling)}",
        else: aged()

    if reason && Enum.any?(ports, &held?/1), do: reason
  end

  @aged_fresh_s 60

  # The aged run a queue publishes as `queue-*/aged.json` (`testing/FR-1408`),
  # refreshed within a minute, as `Gatehouse.HeavyRun.Queue.aged/0` reads it.
  defp aged do
    state = System.get_env("XDG_STATE_HOME") || Path.join(System.user_home!(), ".local/state")
    now = System.os_time(:second)

    Path.join(state, "gatehouse/queue-*/aged.json")
    |> Path.wildcard()
    |> Enum.find_value(fn path ->
      with {:ok, text} <- File.read(path),
           {:ok, %{"id" => id, "load_wait_since" => since, "refreshed" => at}}
           when is_binary(id) and is_integer(since) and is_integer(at) <- JSON.decode(text),
           true <- now - at <= @aged_fresh_s do
        "heavy run #{id} has waited #{now - since} s on the load"
      else
        _ -> nil
      end
    end)
  end

  @doc "This machine's load ceiling, read once per process."
  @spec ceiling() :: float()
  def ceiling do
    with nil <- Process.get({__MODULE__, :ceiling}) do
      ceiling = per_cpu(config() || []) * cpus()
      Process.put({__MODULE__, :ceiling}, ceiling)
      ceiling
    end
  end

  defp held?(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        false

      {:error, :eaddrinuse} ->
        true

      _ ->
        false
    end
  end

  defp per_cpu(config) do
    heavy = if is_list(config[:heavy]), do: config[:heavy], else: []

    case {heavy[:load_per_cpu], Float.parse(System.get_env("GATEHOUSE_LOAD_PER_CPU", ""))} do
      {set, _} when is_number(set) and set > 0 -> set * 1.0
      {_, {env, ""}} when env > 0 -> env
      _ -> 1.5
    end
  end

  defp cpus do
    case Integer.parse(System.get_env("GATEHOUSE_SEAT_CPUS", "")) do
      {cpus, ""} when cpus > 0 -> cpus
      _ -> Gatehouse.GateSlot.machine_cpus()
    end
  end

  defp number(value) when value == trunc(value), do: Integer.to_string(trunc(value))
  defp number(value), do: Float.to_string(Float.round(value * 1.0, 2))

  defp temp(name),
    do:
      Path.join(
        System.tmp_dir!(),
        "#{name}-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

  defp git(args, env \\ []) do
    case System.cmd("git", args, env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, String.trim(out)}
    end
  end
end
