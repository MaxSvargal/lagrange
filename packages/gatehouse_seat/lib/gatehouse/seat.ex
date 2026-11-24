defmodule Gatehouse.Seat do
  @moduledoc """
  The one seat a machine admits gate runs through (`gates/FR-056`,
  `gates/FR-057`), shared by every product and worktree of the account.

  The capacity has a CPU and a memory dimension. A run's share is its kind's
  CPU weight and its rung's reservation (`reservation/2`); it holds the
  share as a listening loopback port of its own process, so the kernel frees
  the share when the process dies. A record beside the port names the run;
  the port alone decides. A waiter waits in arrival order: a freed share goes
  to the earliest waiter it fits, and a waiter older than the starvation age
  holds back every later one. A gone waiter is dropped by the next reader. A
  worktree holds or waits for one run at a time. A light run takes one of
  the light shares outside the capacity, so heavy work never holds it back.
  """

  alias Gatehouse.Seat.{Lines, Machine, Peak, Records}

  @default_memory_gb 6
  @starve_after_s 600
  @retry_ms 500
  @reserve_mb 2048
  @held_env "GATEHOUSE_SEAT_HELD"

  @type kind :: :heavy | :gate | :light
  @type request :: %{
          run: String.t(),
          rung: String.t(),
          kind: kind(),
          worktree: Path.t(),
          label: String.t(),
          pid: String.t(),
          cpu: number(),
          memory_mb: non_neg_integer(),
          source: :measured | :default | :light
        }
  @type holder :: %{
          socket: port(),
          port: pos_integer(),
          request: request(),
          share: map(),
          peak: Peak.t(),
          opts: keyword()
        }

  @doc "The seat's directory: `state:`, else `$XDG_STATE_HOME/gatehouse`, with `seat` under it."
  @spec dir(keyword()) :: Path.t()
  def dir(opts \\ []), do: Path.join(base(opts), "seat")

  @doc false
  @spec base(keyword()) :: Path.t()
  def base(opts) do
    opts[:state] ||
      Path.join(
        System.get_env("XDG_STATE_HOME") || Path.join(System.user_home!(), ".local/state"),
        "gatehouse"
      )
  end

  @doc "The log file of run `run`."
  @spec log_path(String.t(), keyword()) :: Path.t()
  def log_path(run, opts \\ []), do: Path.join([dir(opts), "logs", run <> ".log"])

  @doc "A new run id."
  @spec run_id() :: String.t()
  def run_id,
    do:
      "r" <>
        Integer.to_string(System.os_time(:microsecond), 36) <>
        Integer.to_string(:rand.uniform(1295), 36)

  @doc "The seat's capacity: `cpus:` and `memory_gb:`, else the machine's CPUs and memory less a reserve."
  @spec capacity(keyword()) :: %{cpus: number(), memory_mb: non_neg_integer()}
  def capacity(opts \\ []) do
    memory =
      case opts[:memory_gb] do
        gb when is_number(gb) and gb > 0 -> round(gb * 1024)
        _ -> Machine.memory_mb() |> then(&max(&1 - max(@reserve_mb, div(&1, 10)), 1024))
      end

    %{cpus: opts[:cpus] || Machine.cpus(), memory_mb: memory}
  end

  @doc """
  A request for a share of `kind` for `rung`, from the worktree `worktree:`
  (the working directory) as run `run:` (a new id). Its CPU is `cpu:`, else
  a gate run's quarter of the CPUs, a heavy run's rest; its memory is the
  rung's reservation.
  """
  @spec request(String.t(), kind(), keyword()) :: request()
  def request(rung, kind, opts \\ []) do
    %{cpus: cpus} = capacity(opts)
    gate = max(1, div(cpus, 4))
    {memory, source} = if kind == :light, do: {0, :light}, else: reservation(rung, opts)

    %{
      run: opts[:run] || run_id(),
      rung: rung,
      kind: kind,
      worktree: Path.expand(opts[:worktree] || File.cwd!()),
      label: opts[:label] || "mix #{rung}",
      pid: System.pid(),
      cpu: opts[:cpu] || cpu(kind, cpus, gate),
      memory_mb: memory,
      source: source
    }
  end

  defp cpu(:light, _cpus, _gate), do: 0
  defp cpu(:gate, _cpus, gate), do: gate
  defp cpu(:heavy, cpus, gate), do: max(gate, cpus - gate)

  @doc """
  The memory `rung` reserves in MiB and where it comes from: 1.5 times the
  median peak of its last three measured runs, rounded up to 0.5 GiB, once
  three exist, else `default_memory_gb:` (#{@default_memory_gb}).
  """
  @spec reservation(String.t(), keyword()) :: {pos_integer(), :measured | :default}
  def reservation(rung, opts \\ []) do
    peaks =
      for %{"gate" => ^rung, "peak" => peak} when is_integer(peak) and peak > 0 <- Peak.rows(opts),
          do: peak

    case Enum.take(peaks, -3) do
      [_, _, _] = last ->
        median = last |> Enum.sort() |> Enum.at(1)
        half_gib = 512 * 1024 * 1024
        {div(3 * median + 2 * half_gib - 1, 2 * half_gib) * 512, :measured}

      _ ->
        {default_memory_mb(opts), :default}
    end
  end

  @doc "The memory an unmeasured rung reserves, in MiB."
  @spec default_memory_mb(keyword()) :: pos_integer()
  def default_memory_mb(opts \\ []),
    do: round((opts[:default_memory_gb] || @default_memory_gb) * 1024)

  @doc """
  Takes a share for `request`, waiting in arrival order: `{:ok, holder}`, or
  `{:refused, message}` when its worktree already holds or waits. Each wait
  line, and the line naming the share once taken, goes to `out:` (stderr).
  """
  @spec take(request(), keyword()) :: {:ok, holder()} | {:refused, String.t()}
  def take(request, opts \\ []), do: take(request, opts, nil)

  defp take(request, opts, said) do
    case ask(request, opts) do
      {:wait, why} ->
        line = Lines.wait(request, why, opts)
        if line != said, do: out(opts, line)
        Process.sleep(opts[:retry_ms] || @retry_ms)
        take(request, opts, line)

      {:ok, holder} ->
        out(opts, Lines.held(holder, opts))
        {:ok, holder}

      refused ->
        refused
    end
  end

  @doc """
  One try for a share: `{:ok, holder}`, `{:wait, why}` with the request
  queued as a waiter, or `{:refused, message}`. `why` holds the request's
  `place`, the dimensions `short` and the `holders`.
  """
  @spec ask(request(), keyword()) ::
          {:ok, holder()} | {:wait, map()} | {:refused, String.t()}
  def ask(request, opts \\ []) do
    Records.locked(opts, fn ->
      holders = holders(opts)
      waiters = opts |> waiters() |> Enum.reject(& &1["scope"])

      with :ok <- one_per_worktree(request, holders, waiters) do
        admit(request, holders, waiters, opts)
      end
    end)
  end

  @doc "Frees `holder`'s share; a run that ended with `status` 0 or 1 adds its peak to the ledger."
  @spec release(holder(), non_neg_integer()) :: :ok
  def release(holder, status \\ 0) do
    Peak.stop(holder.peak, status, holder.opts)
    File.rm(Records.record_path(holder.port, holder.opts))

    if System.get_env(@held_env) == marker(holder.port, holder.request.run),
      do: System.delete_env(@held_env)

    :gen_tcp.close(holder.socket)
    :ok
  end

  @doc "Whether this process runs inside a share an ancestor holds, which a run here then shares."
  @spec held?(keyword()) :: boolean()
  def held?(opts \\ []) do
    with [port, run] <- String.split(System.get_env(@held_env, ""), ":", parts: 2),
         {port, ""} <- Integer.parse(port),
         %{"run" => ^run} <- Records.read(Records.record_path(port, opts)) do
      not Records.free?(port)
    else
      _ -> false
    end
  end

  defdelegate holders(opts \\ []), to: Records
  defdelegate waiters(opts \\ []), to: Records

  @doc "Status lines: the capacity and what is free, each holder, each waiter with why it waits."
  @spec status(keyword()) :: [String.t()]
  def status(opts \\ []) do
    {holders, waiters} = Records.locked(opts, fn -> {holders(opts), waiters(opts)} end)
    cap = capacity(opts)
    free = free(cap, holders)
    now = System.os_time(:second)

    held =
      for holder <- holders do
        "  #{holder["run"]}  #{holder["rung"] || holder["kind"]}  #{Lines.size(holder)}  " <>
          "held #{Lines.age(now, holder["since"])}  #{holder["worktree"]}"
      end

    waiting =
      for {waiter, place} <- Enum.with_index(waiters, 1) do
        "  #{place}. #{waiter["run"]}  #{waiter["rung"]}  needs #{Lines.size(waiter)}  " <>
          "waiting #{Lines.age(now, waiter["since"])}  " <>
          reason(waiter, Enum.take(waiters, place - 1), holders, free, now, opts)
      end

    [
      "seat #{dir(opts)}: #{cap.cpus} CPUs, #{Lines.gib(cap.memory_mb)} GiB; " <>
        "free #{free.cpus} CPUs, #{Lines.gib(free.memory_mb)} GiB",
      "holders:" | none(held)
    ] ++ ["waiters:" | none(waiting)]
  end

  defp reason(%{"scope" => scope}, _ahead, _holders, _free, _now, _opts) when is_binary(scope),
    do: "waits for #{scope}"

  defp reason(waiter, ahead, holders, free, now, opts) do
    ahead = Enum.reject(ahead, & &1["scope"])
    on = Enum.map_join(holders, ", ", &"#{&1["run"]} (#{Lines.age(now, &1["since"])})")
    on = if on == "", do: "", else: "waits on #{on}; "

    case blocker(ahead, free, now, opts) do
      nil -> on <> "short: " <> Enum.map_join(short(waiter, free), ", ", &to_string/1)
      first -> on <> "behind #{first["run"]}"
    end
  end

  defp none([]), do: ["  none"]
  defp none(lines), do: lines

  defp one_per_worktree(%{kind: :light}, _holders, _waiters), do: :ok

  defp one_per_worktree(request, holders, waiters) do
    same =
      &(&1["worktree"] == request.worktree and &1["run"] != request.run and &1["kind"] != "light")

    case Enum.find(holders ++ waiters, same) do
      nil ->
        :ok

      %{"run" => run} ->
        {:refused,
         "seat: #{request.worktree} already has run #{run}; wait for it with " <>
           "`mix gatehouse.heavy wait #{run}` or stop it with `mix gatehouse.heavy cancel #{run}`"}
    end
  end

  defp admit(%{kind: :light} = request, _holders, waiters, opts) do
    case Records.bind(Records.light_ports(opts)) do
      {:ok, socket, port} -> {:ok, hold(request, socket, port, waiters, opts)}
      :full -> wait(request, waiters, %{place: 0, short: [:light], holders: []}, opts)
    end
  end

  defp admit(request, holders, waiters, opts) do
    free = free(capacity(opts), holders)
    now = System.os_time(:second)
    {ahead, place} = ahead(request, waiters)
    held = Enum.reject(holders, &(&1["kind"] == "light"))
    why = %{place: place, short: short(request, free), holders: held}

    cond do
      first = blocker(ahead, free, now, opts) ->
        wait(request, waiters, Map.put(why, :behind, first), opts)

      why.short != [] ->
        wait(request, waiters, why, opts)

      true ->
        case Records.bind(Records.share_ports(opts)) do
          {:ok, socket, port} -> {:ok, hold(request, socket, port, waiters, opts)}
          :full -> wait(request, waiters, %{why | short: [:ports]}, opts)
        end
    end
  end

  defp wait(request, waiters, why, opts) do
    Records.queue(request, waiters, opts)
    {:wait, why}
  end

  defp ahead(request, waiters) do
    case Enum.find_index(waiters, &(&1["run"] == request.run)) do
      nil -> {waiters, length(waiters) + 1}
      index -> {Enum.take(waiters, index), index + 1}
    end
  end

  # The first waiter ahead that takes the room first: one that fits it, or
  # one past the starvation age whether it fits or not.
  defp blocker(ahead, free, now, opts) do
    starve = opts[:starve_after_s] || @starve_after_s

    Enum.find(ahead, fn waiter ->
      short(waiter, free) == [] or now - (waiter["since"] || now) >= starve
    end)
  end

  defp short(%{cpu: cpu, memory_mb: memory}, free),
    do: short(%{"cpu" => cpu, "memory_mb" => memory}, free)

  defp short(%{"cpu" => cpu, "memory_mb" => memory}, free) do
    Enum.filter([cpu: cpu > free.cpus, memory: memory > free.memory_mb], &elem(&1, 1))
    |> Keyword.keys()
  end

  defp free(cap, holders) do
    held = Enum.reject(holders, &(&1["kind"] == "light"))

    %{
      cpus: cap.cpus - Enum.sum(Enum.map(held, &(&1["cpu"] || 0))),
      memory_mb: cap.memory_mb - Enum.sum(Enum.map(held, &(&1["memory_mb"] || 0)))
    }
  end

  defp hold(request, socket, port, waiters, opts) do
    for %{"run" => run, "path" => path} <- waiters, run == request.run, do: File.rm(path)

    record =
      request
      |> Records.record()
      |> Map.merge(%{"port" => port, "log" => log_path(request.run, opts)})

    Records.write(Records.record_path(port, opts), record)
    System.put_env(@held_env, marker(port, request.run))

    %{
      socket: socket,
      port: port,
      request: request,
      share: %{cpu: request.cpu, memory_mb: request.memory_mb, source: request.source},
      peak: Peak.start(request.rung, request.run),
      opts: opts
    }
  end

  defp marker(port, run), do: "#{port}:#{run}"

  defp out(opts, line), do: (opts[:out] || (&IO.puts(:stderr, &1))).(line)
end
