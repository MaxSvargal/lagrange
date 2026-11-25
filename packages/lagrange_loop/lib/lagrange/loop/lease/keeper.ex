defmodule Lagrange.Loop.Lease.Keeper do
  @moduledoc """
  Renews a running loop's keys every 30 seconds while its runner lives
  (`coding-loop/FR-301`), linked to the runner. A renewal that finds no key
  of its epoch means the loop was reaped: the keeper exits, and the link
  takes the runner down. A renewal the store fails is logged and tried
  again at the next interval.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Loop.Store.Lease

  @every 30_000

  @doc "Starts the keeper of `loop_id` at `epoch`, linked to the caller; keys expire `stale_after` seconds after each renewal."
  @spec start_link(String.t(), pos_integer(), pos_integer(), keyword()) :: pid()
  def start_link(loop_id, epoch, stale_after, opts \\ []) do
    every = Keyword.get(opts, :every, @every)
    callers = [self() | Process.get(:"$callers", [])]

    spawn_link(fn ->
      Process.put(:"$callers", callers)
      keep(loop_id, epoch, stale_after, every)
    end)
  end

  defp keep(loop_id, epoch, stale_after, every) do
    case renewed(loop_id, epoch, stale_after) do
      0 ->
        exit({:reaped, loop_id})

      _ ->
        Process.sleep(every)
        keep(loop_id, epoch, stale_after, every)
    end
  end

  defp renewed(loop_id, epoch, stale_after) do
    Lease.renew(loop_id, epoch, stale_after)
  rescue
    error ->
      Logger.warning("loop #{loop_id}: lease renewal failed: #{Exception.message(error)}")
      :error
  end
end
