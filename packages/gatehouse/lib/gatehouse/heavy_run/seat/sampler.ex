defmodule Gatehouse.HeavyRun.Seat.Sampler do
  @moduledoc """
  Reads the seat's one-minute load every 15 s (`GATEHOUSE_LOAD_SAMPLE_MS`)
  while a heavy run or a gate runs (`testing/FR-1346`, `testing/FR-1349`), so
  each run and each step can name the highest load it saw.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Seat

  @interval_ms 15_000

  @doc """
  Starts a sampler linked to the caller, with a first reading now. It is a
  task, so it names the caller in `$callers` and reads the seams the caller
  scoped (`Gatehouse.Config.override/1`).
  """
  @spec start() :: pid()
  def start do
    interval = interval()
    {:ok, pid} = Task.start_link(fn -> loop([sample()], interval) end)
    pid
  end

  @doc """
  The highest load read since `since_ms` (`System.monotonic_time(:millisecond)`),
  a reading taken now included; nil when none could be read.
  """
  @spec max_since(pid(), integer()) :: float() | nil
  def max_since(sampler, since_ms) do
    ref = make_ref()
    send(sampler, {:max, since_ms, self(), ref})

    receive do
      {^ref, max} -> max
    after
      5_000 -> nil
    end
  end

  @doc "Stops the sampler."
  @spec stop(pid()) :: :ok
  def stop(sampler) do
    Process.unlink(sampler)
    Process.exit(sampler, :kill)
    :ok
  end

  defp loop(samples, interval) do
    receive do
      {:max, since, from, ref} ->
        samples = [sample() | samples]
        loads = for {at, load} <- samples, at >= since, is_number(load), do: load
        send(from, {ref, if(loads == [], do: nil, else: Enum.max(loads))})
        loop(samples, interval)
    after
      interval -> loop(Enum.take([sample() | samples], 10_000), interval)
    end
  end

  defp sample, do: {System.monotonic_time(:millisecond), Seat.one_minute()}

  defp interval do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_LOAD_SAMPLE_MS") || "") do
      {ms, ""} when ms > 0 -> ms
      _ -> @interval_ms
    end
  end
end
