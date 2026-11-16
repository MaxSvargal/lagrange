defmodule Gatehouse.Capped do
  @moduledoc """
  Runs a rule or a step in a process of its own under a heap cap
  (`verification/FR-904`) and measures the step's peak: the memory of every
  process that shares its group leader (`verification/FR-905`).
  """
  @moduledoc tier: :internal

  @mb 1024 * 1024
  @caps %{rule: 1024 * @mb, step: 4096 * @mb}
  @sample_ms 200

  @doc """
  `fun.()` in a process capped at `cap` bytes of heap: `{:ok, value, peak}`,
  `{:killed, peak}` when the cap stopped it, or `{:exit, reason}`. `peak` is
  the most memory the process and those sharing its group leader held at
  once, sampled every #{@sample_ms} ms; 0 without `sample: true` or for a
  process that ended before its first sample.

  A sample walks every process of the node, so it runs in a sampler of its
  own: the end of `fun` is answered at once, never after a walk that a busy
  node slows down. `held:` replaces the walk, for a test.
  """
  def run(fun, cap, opts \\ []) do
    sample? = Keyword.get(opts, :sample, false)
    leader = if sample?, do: forwarder(Process.group_leader()), else: Process.group_leader()
    parent = self()
    callers = [parent | Process.get(:"$callers", [])]
    words = div(cap, :erlang.system_info(:wordsize))

    {pid, ref} =
      :erlang.spawn_opt(
        fn ->
          Process.group_leader(self(), leader)
          Process.put(:"$callers", callers)
          send(parent, {self(), :value, fun.()})
        end,
        [:monitor, max_heap_size: %{size: words, kill: true, error_logger: false}]
      )

    sampler = if sample?, do: sampler(parent, ref, leader, Keyword.get(opts, :held, &held/1))
    result = await(pid, ref, 0, nil)

    if sample? do
      Process.exit(sampler, :kill)
      Process.exit(leader, :kill)
    end

    result
  end

  defp await(pid, ref, peak, value) do
    receive do
      {^pid, :value, value} ->
        await(pid, ref, peak, {:value, value})

      {:peak, ^ref, bytes} ->
        await(pid, ref, max(peak, bytes), value)

      {:DOWN, ^ref, :process, ^pid, reason} ->
        peak = flush(ref, peak)

        case {value, reason} do
          {{:value, value}, :normal} -> {:ok, value, peak}
          {_, :killed} -> {:killed, peak}
          {_, reason} -> {:exit, reason}
        end
    end
  end

  defp flush(ref, peak) do
    receive do
      {:peak, ^ref, bytes} -> flush(ref, max(peak, bytes))
    after
      0 -> peak
    end
  end

  defp sampler(parent, ref, leader, held) do
    spawn(fn -> sample(parent, ref, leader, held) end)
  end

  defp sample(parent, ref, leader, held) do
    receive do
    after
      @sample_ms -> send(parent, {:peak, ref, held.(leader)})
    end

    sample(parent, ref, leader, held)
  end

  defp held(leader) do
    for pid <- Process.list(),
        [group_leader: ^leader, memory: bytes] <- [Process.info(pid, [:group_leader, :memory])],
        reduce: 0,
        do: (sum -> sum + bytes)
  end

  defp forwarder(target), do: spawn(fn -> forward(target) end)

  defp forward(target) do
    receive do
      message ->
        send(target, message)
        forward(target)
    end
  end

  @doc "The heap cap of a `:rule` or a `:step`: `GATEHOUSE_HEAP_CAP` (MB) for both, else 1 GB and 4 GB."
  def cap(kind) do
    case Integer.parse(System.get_env("GATEHOUSE_HEAP_CAP", "")) do
      {mb, ""} when mb > 0 -> mb * @mb
      _ -> Map.fetch!(@caps, kind)
    end
  end

  @doc "Bytes as whole megabytes."
  def mb(bytes), do: div(bytes, @mb)
end
