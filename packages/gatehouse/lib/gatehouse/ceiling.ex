defmodule Gatehouse.Ceiling do
  @moduledoc """
  Holds a test or gate VM under a memory ceiling (`verification/FR-1179`): one
  process samples `:erlang.memory(:total)` and, past the ceiling, prints the
  ceiling, the total, what the VM runs, its largest processes and those that
  reference the most binary (`verification/FR-1584`) to stderr, then halts. While gate steps run,
  it kills the step holding the most memory instead (`verification/FR-10635`). In a test VM it also caps each new process's heap, with kill.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Budget, Capped}

  @mb 1024 * 1024
  @gb 1024 * @mb
  @most 8 * @gb
  @sample_ms 500
  @largest 5
  @status 137

  @doc """
  Starts the watchdog once per VM; a VM already over its ceiling halts here.
  `heap: true` makes `Gatehouse.Capped.cap(:step)` the heap cap of every
  process spawned after it; `ceiling:` (bytes) replaces `ceiling/0`.
  """
  def start(opts \\ []) do
    if opts[:heap], do: cap_heap(Capped.cap(:step))
    ceiling = Keyword.get_lazy(opts, :ceiling, &ceiling/0)
    check(ceiling, [])

    if Process.whereis(__MODULE__) == nil do
      pid =
        :erlang.spawn_opt(fn -> watch(ceiling, []) end, priority: :high, max_heap_size: 0)

      Process.register(pid, __MODULE__)
    end

    :ok
  end

  @doc """
  The ceiling in bytes: `GATEHOUSE_VM_CEILING` (MB), else `default/1` of the machine's RAM and at
  most half of the seat's share, `Gatehouse.Budget.share/1`. A share is already cut to one run, so a
  quarter of it halted the gate of a large product on a seat that was three quarters free.
  """
  def ceiling(root \\ "/") do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_VM_CEILING") || "") do
      {mb, ""} when mb > 0 -> mb * @mb
      _ -> root |> Budget.ram() |> default() |> within(Budget.share(root))
    end
  end

  defp within(ceiling, nil), do: ceiling
  defp within(ceiling, share), do: min(ceiling, div(share, 2))

  @doc "The smaller of 8 GB and a quarter of `total` bytes of RAM; 8 GB when unknown."
  def default(nil), do: @most
  def default(total), do: min(@most, div(total, 4))

  @doc """
  Names `pid`, whose processes share the group leader `leader`, as a running step of the caller.
  Past the ceiling the watchdog sends the caller `{pid, :over_ceiling, text}` and kills them.
  """
  def step(pid, leader) do
    if watchdog = Process.whereis(__MODULE__), do: send(watchdog, {:step, pid, leader, self()})
    :ok
  end

  defp cap_heap(bytes) do
    words = div(bytes, :erlang.system_info(:wordsize))
    :erlang.system_flag(:max_heap_size, %{size: words, kill: true, error_logger: true})
  end

  defp watch(ceiling, steps) do
    receive do
      {:step, pid, leader, owner} -> watch(ceiling, [{pid, leader, owner} | steps])
    after
      @sample_ms ->
        steps = Enum.filter(steps, fn {pid, _, _} -> Process.alive?(pid) end)
        check(ceiling, steps)
        watch(ceiling, steps)
    end
  end

  defp check(ceiling, steps) do
    total = :erlang.memory(:total)

    cond do
      total <= ceiling ->
        :ok

      steps == [] ->
        halt(total, ceiling)

      true ->
        stop(Enum.max_by(steps, fn {_, leader, _} -> Capped.held(leader) end), total, ceiling)
    end
  end

  defp stop({pid, leader, owner}, total, ceiling) do
    memory = :erlang.memory()

    send(
      owner,
      {pid, :over_ceiling,
       "killed: the VM held #{mb(total)} MB, past GATEHOUSE_VM_CEILING (#{mb(ceiling)} MB), " <>
         "and of its running steps this one held the most, #{mb(Capped.held(leader))} MB " <>
         "(processes #{mb(memory[:processes])} MB, binary #{mb(memory[:binary])} MB, " <>
         "ets #{mb(memory[:ets])} MB)"}
    )

    refs =
      for member <- [pid | Capped.members(leader)] do
        ref = Process.monitor(member)
        Process.exit(member, :kill)
        ref
      end

    for ref <- refs do
      receive do
        {:DOWN, ^ref, :process, _, _} -> :ok
      after
        @sample_ms -> :ok
      end
    end
  end

  defp halt(total, ceiling) do
    memory = :erlang.memory()

    IO.puts(:stderr, """
    gatehouse: this VM holds #{mb(total)} MB, over its ceiling of #{mb(ceiling)} MB \
    (GATEHOUSE_VM_CEILING); halting #{running()}
      processes #{mb(memory[:processes])} MB, binary #{mb(memory[:binary])} MB, \
    ets #{mb(memory[:ets])} MB
      largest: #{largest()}
      held binary: #{held_binary(memory[:binary])}\
    """)

    System.halt(@status)
  end

  defp running do
    args = Enum.map_join(:init.get_plain_arguments(), " ", &to_string/1)
    "`#{String.slice(args, 0, 200)}` in #{File.cwd!()}"
  end

  defp largest do
    Process.list()
    |> Enum.flat_map(fn pid ->
      case Process.info(pid, :memory) do
        {:memory, bytes} -> [{bytes, pid}]
        nil -> []
      end
    end)
    |> Enum.sort(:desc)
    |> Enum.take(@largest)
    |> Enum.map_join("; ", fn {bytes, pid} -> "#{inspect(pid)} #{mb(bytes)} MB #{what(pid)}" end)
  end

  defp held_binary(binary) do
    held =
      Process.list()
      |> Enum.flat_map(fn pid ->
        case Process.info(pid, :binary) do
          {:binary, [_ | _] = refs} -> [{Enum.sum_by(refs, &elem(&1, 1)), pid}]
          _ -> []
        end
      end)
      |> Enum.sort(:desc)
      |> Enum.take(@largest)

    entries =
      Enum.map(held, fn {bytes, pid} -> "#{inspect(pid)} #{mb(bytes)} MB #{what(pid)}" end)

    share = div(100 * Enum.sum_by(held, &elem(&1, 0)), max(binary, 1))
    Enum.join(entries ++ ["top five reference #{share}% of binary"], "; ")
  end

  defp what(pid), do: labelled(pid) || registered(pid) || initial(pid)

  defp registered(pid) do
    case Process.info(pid, :registered_name) do
      {:registered_name, name} when is_atom(name) -> inspect(name)
      _ -> nil
    end
  end

  defp initial(pid) do
    {module, fun, arity} = :proc_lib.translate_initial_call(pid)
    Exception.format_mfa(module, fun, arity)
  end

  defp labelled(pid) do
    case :proc_lib.get_label(pid) do
      :undefined -> nil
      label -> inspect(label)
    end
  end

  defp mb(bytes), do: div(bytes, @mb)
end
