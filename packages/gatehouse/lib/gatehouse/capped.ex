defmodule Gatehouse.Capped do
  @moduledoc """
  Runs a rule or a step in a process of its own under a heap cap
  (`verification/FR-904`) and measures the step's peak: the largest heap a
  process sharing its group leader held after a garbage collection
  (`verification/FR-905`).
  """
  @moduledoc tier: :internal

  @mb 1024 * 1024
  @caps %{rule: 1024 * @mb, step: 4096 * @mb}
  @sample_ms 200

  @doc """
  `fun.()` in a process capped at `cap` bytes of heap: `{:ok, value, peak}`,
  `{:killed, peak}` when the cap stopped it, `{:over_ceiling, text, peak}` when
  `Gatehouse.Ceiling` stopped it (only with `sample: true`), or `{:exit, reason}`. With
  `sample: true`, `peak` is the largest heap one process sharing its group
  leader held right after a garbage collection (`Gatehouse.Capped.Heaps`), at
  least #{div(4 * 1024 * 1024, @mb)} MB; 0 without `sample: true`.

  `measure: :sampled`, the answer of `measure/1` when another process holds
  the node's system monitor, falls back to the most memory the process and
  those sharing its group leader held at once, sampled every #{@sample_ms} ms,
  0 for a process that ended before its first sample. A sample walks every
  process of the node, so it runs in a sampler of its own: the end of `fun`
  is answered at once, never after a walk that a busy node slows down.
  `held:` replaces the walk, for a test, and implies `:sampled`.

  When `Gatehouse.Capped.Heaps` does not answer within `heaps_timeout:` ms
  (5000), the run keeps its result and reports the floor (`verification/FR-905/S4`).
  """
  def run(fun, cap, opts \\ []) do
    sample? = Keyword.get(opts, :sample, false)
    leader = if sample?, do: forwarder(Process.group_leader()), else: Process.group_leader()
    timeout = Keyword.get(opts, :heaps_timeout, 5000)
    measure = if sample?, do: Keyword.get_lazy(opts, :measure, fn -> measure(opts) end)

    measure =
      if measure == :heap and Gatehouse.Capped.Heaps.watch(leader, timeout) == :late,
        do: :late,
        else: measure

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

    if sample?, do: Gatehouse.Ceiling.step(pid, leader)

    sampler =
      if measure == :sampled,
        do: sampler(parent, ref, leader, Keyword.get(opts, :held, &held/1))

    result = await(pid, ref, 0, nil)
    if sampler, do: Process.exit(sampler, :kill)

    result =
      case measure do
        :heap -> peak(result, Gatehouse.Capped.Heaps.take(leader, timeout))
        :late -> peak(result, Gatehouse.Capped.Heaps.floor_bytes())
        _ -> result
      end

    if sample?, do: Process.exit(leader, :kill)
    result
  end

  @doc """
  How a sampled run measures its peak: `:heap` while `Gatehouse.Capped.Heaps`
  holds the node's system monitor, `:sampled` when another process holds it
  or `held:` is given.
  """
  def measure(opts \\ []) do
    cond do
      Keyword.has_key?(opts, :held) -> :sampled
      Gatehouse.Capped.Heaps.ensure() == :ok -> :heap
      true -> :sampled
    end
  end

  defp peak({:ok, value, _}, bytes), do: {:ok, value, bytes}
  defp peak({:killed, _}, bytes), do: {:killed, bytes}
  defp peak({:over_ceiling, text, _}, bytes), do: {:over_ceiling, text, bytes}
  defp peak(other, _bytes), do: other

  defp await(pid, ref, peak, value) do
    receive do
      {^pid, :value, value} ->
        await(pid, ref, peak, {:value, value})

      {^pid, :over_ceiling, text} ->
        await(pid, ref, peak, value || {:over_ceiling, text})

      {:peak, ^ref, bytes} ->
        await(pid, ref, max(peak, bytes), value)

      {:DOWN, ^ref, :process, ^pid, reason} ->
        peak = flush(ref, peak)

        case {value, reason} do
          {{:value, value}, :normal} -> {:ok, value, peak}
          {{:over_ceiling, text}, :killed} -> {:over_ceiling, text, peak}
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

  @doc "The bytes the processes sharing `leader` hold."
  def held(leader) do
    for pid <- members(leader),
        {:memory, bytes} <- [Process.info(pid, :memory)],
        reduce: 0,
        do: (sum -> sum + bytes)
  end

  @doc "The processes sharing the group leader `leader`."
  def members(leader),
    do: Enum.filter(Process.list(), &(Process.info(&1, :group_leader) == {:group_leader, leader}))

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
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_HEAP_CAP") || "") do
      {mb, ""} when mb > 0 -> mb * @mb
      _ -> Map.fetch!(@caps, kind)
    end
  end

  @doc "Bytes as whole megabytes."
  def mb(bytes), do: div(bytes, @mb)
end
