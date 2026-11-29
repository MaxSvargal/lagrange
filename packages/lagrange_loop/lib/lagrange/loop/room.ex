defmodule Lagrange.Loop.Room do
  @moduledoc """
  Whether the servers have room for a new turn (`coding-loop/FR-1922`): the
  check seats together under 90% busy, their five-minute load over their
  CPUs from each seat's report, and this machine not overloaded, its
  one-minute load net of stolen time under its cores and no page swapped
  out over one second. A seat that does not answer holds nothing.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Remote
  alias Lagrange.Loop.HostProfile

  @busy 0.9
  @swap_gap 1_000

  @doc """
  `:ok`, or `{:wait, reason}` naming what has no room. `:load_reader`
  replaces this machine's reading, `:ci_reader` the seat reports (`[%{"cpus",
  "load"}]`), and `:root` names the checkout whose seats are asked.
  """
  @spec check(keyword()) :: :ok | {:wait, String.t()}
  def check(opts \\ []) do
    off = Lagrange.Loop.Config.room() == :off
    load = opts[:load_reader] || if(off, do: fn -> %{load: 0.0, cores: 1} end, else: &reading/0)
    seats = opts[:ci_reader] || if(off, do: fn -> [] end, else: fn -> reports(opts[:root]) end)

    with :ok <- machine(load.()), do: ci(seats.())
  end

  @doc "This machine's `HostProfile.reading/0` with `:swapped`, pages swapped out over one second."
  @spec reading() :: map()
  def reading do
    before = swap_out()
    Process.sleep(@swap_gap)
    Map.put(HostProfile.reading(), :swapped, max(swap_out() - before, 0))
  end

  defp machine(reading) do
    load = reading.load * (1 - Map.get(reading, :steal, 0))
    swapped = Map.get(reading, :swapped, 0)

    cond do
      load >= reading.cores ->
        {:wait, "waiting: load #{figure(load)} over #{reading.cores} cores"}

      swapped > 0 ->
        {:wait, "waiting: #{swapped} pages swapped out in 1 s"}

      true ->
        :ok
    end
  end

  defp ci(reports) do
    seats =
      for %{"cpus" => c, "load" => l} = r <- reports,
          is_number(c) and c > 0 and is_number(l),
          do: {r, c, l}

    cpus = Enum.sum(for {_, c, _} <- seats, do: c)
    load = Enum.sum(for {_, _, l} <- seats, do: l)

    if cpus > 0 and load / cpus >= @busy do
      names = Enum.map_join(seats, ", ", fn {r, _, _} -> to_string(r["seat"]) end)

      {:wait,
       "waiting: checks #{round(100 * min(load / cpus, 1))}% busy on #{names} " <>
         "(load #{figure(load)} of #{cpus} CPUs)"}
    else
      :ok
    end
  end

  defp reports(root) do
    for seat <- Remote.seats(root || Gatehouse.Config.root()),
        {:ok, report} <- [Remote.report(seat)],
        do: report
  rescue
    _ -> []
  end

  defp swap_out do
    with {:ok, text} <- File.read("/proc/vmstat"),
         [_, n] <- Regex.run(~r/^pswpout (\d+)$/m, text) do
      String.to_integer(n)
    else
      _ -> 0
    end
  end

  defp figure(x) do
    x |> Kernel./(1) |> :erlang.float_to_binary(decimals: 1) |> String.replace_suffix(".0", "")
  end
end
