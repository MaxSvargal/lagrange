defmodule Lagrange.Loop.Room do
  @moduledoc """
  Whether this machine has room for a new turn (`coding-loop/FR-1922`): no
  page swapped out over one second. Neither the load, which the checks make,
  nor the check seats ever hold a turn.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.HostProfile

  @swap_gap 1_000

  @doc """
  `:ok`, or `{:wait, reason}` naming the swap growth. `:load_reader` replaces
  this machine's reading.
  """
  @spec check(keyword()) :: :ok | {:wait, String.t()}
  def check(opts \\ []) do
    off = Lagrange.Loop.Config.room() == :off
    read = opts[:load_reader] || if(off, do: fn -> %{swapped: 0} end, else: &reading/0)

    case Map.get(read.(), :swapped, 0) do
      swapped when swapped > 0 -> {:wait, "waiting: #{swapped} pages swapped out in 1 s"}
      _ -> :ok
    end
  end

  @doc "This machine's `HostProfile.reading/0` with `:swapped`, pages swapped out over one second."
  @spec reading() :: map()
  def reading do
    before = swap_out()
    Process.sleep(@swap_gap)
    Map.put(HostProfile.reading(), :swapped, max(swap_out() - before, 0))
  end

  defp swap_out do
    with {:ok, text} <- File.read("/proc/vmstat"),
         [_, n] <- Regex.run(~r/^pswpout (\d+)$/m, text) do
      String.to_integer(n)
    else
      _ -> 0
    end
  end
end
