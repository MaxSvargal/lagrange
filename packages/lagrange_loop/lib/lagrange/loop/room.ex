defmodule Lagrange.Loop.Room do
  @moduledoc """
  Whether this machine has room for a new turn (`coding-loop/FR-1922`): no
  page swapped out over one second while its memory pressure shows it pages,
  and the host's one admission decision (`Gatehouse.HeavyRun.Room`,
  `testing/FR-9330`) lets a turn in, product work behind better-ranked
  waiters. The check seats never hold a turn.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.HostProfile

  @swap_gap 1_000

  @doc """
  `:ok`, or `{:wait, reason}` naming the swap growth or the host's reason.
  `:load_reader` replaces this machine's reading, `:reading` the host's.
  """
  @spec check(keyword()) :: :ok | {:wait, String.t()}
  def check(opts \\ []) do
    off = Lagrange.Loop.Config.room() == :off
    read = opts[:load_reader] || if(off, do: fn -> %{swapped: 0} end, else: &reading/0)

    reading = read.()
    swapped = Map.get(reading, :swapped, 0)

    # A host with free memory still swaps out cold pages: no shortage while nothing stalls on it.
    if swapped > 0 and Gatehouse.HeavyRun.Room.pages?(reading[:mem_some]),
      do: {:wait, "waiting: #{swapped} pages swapped out in 1 s"},
      else: host(off and not Keyword.has_key?(opts, :reading), opts)
  end

  defp host(true, _opts), do: :ok

  defp host(false, opts) do
    case Gatehouse.HeavyRun.Room.check("turn", {2, 0}, Keyword.take(opts, [:reading])) do
      nil -> :ok
      reason -> {:wait, "waiting: " <> reason}
    end
  end

  @doc """
  This machine's `HostProfile.reading/0` with `:swapped`, pages swapped out over one second, and
  `:mem_some`, its memory pressure.
  """
  @spec reading() :: map()
  def reading do
    swapped = swapped(~w(pswpout))
    mem_some = Gatehouse.HeavyRun.Room.memory_pressure()
    Map.merge(HostProfile.reading(), %{swapped: swapped, mem_some: mem_some})
  end

  @doc "The pages this machine swapped over one second, by the `/proc/vmstat` counters `names`."
  @spec swapped([String.t()]) :: non_neg_integer()
  def swapped(names) do
    before = pages(names)
    Process.sleep(@swap_gap)
    max(pages(names) - before, 0)
  end

  defp pages(names) do
    case File.read("/proc/vmstat") do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            [name, n] <- [String.split(line)],
            name in names,
            reduce: 0,
            do: (sum -> sum + String.to_integer(n))

      _ ->
        0
    end
  end
end
