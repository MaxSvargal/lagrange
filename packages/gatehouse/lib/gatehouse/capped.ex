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
  once, sampled; 0 without `sample: true`.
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

    if sample?, do: Process.send_after(self(), {:sample, ref}, @sample_ms)

    result = await(pid, ref, leader, sample?, 0, nil)
    if sample?, do: Process.exit(leader, :kill)
    result
  end

  defp await(pid, ref, leader, sample?, peak, value) do
    receive do
      {^pid, :value, value} ->
        await(pid, ref, leader, sample?, peak, {:value, value})

      {:sample, ^ref} ->
        Process.send_after(self(), {:sample, ref}, @sample_ms)
        await(pid, ref, leader, sample?, max(peak, held(leader)), value)

      {:DOWN, ^ref, :process, ^pid, reason} ->
        flush(ref)
        peak = if sample?, do: max(peak, held(leader)), else: peak

        case {value, reason} do
          {{:value, value}, :normal} -> {:ok, value, peak}
          {_, :killed} -> {:killed, peak}
          {_, reason} -> {:exit, reason}
        end
    end
  end

  defp flush(ref) do
    receive do
      {:sample, ^ref} -> flush(ref)
    after
      0 -> :ok
    end
  end

  defp held(leader) do
    for pid <- Process.list(),
        {:group_leader, ^leader} <- [Process.info(pid, :group_leader)],
        {:memory, bytes} <- [Process.info(pid, :memory)],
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
