defmodule Lagrange.Loop.Lease.Keeper do
  @moduledoc """
  Renews a running loop's keys every 30 seconds while its runner lives
  (`coding-loop/FR-301`), linked to the runner. A renewal that finds no key
  of its epoch means the loop was reaped: the keeper exits, and the link
  takes the runner down. A renewal the store fails is logged and tried
  again at the next interval. A loop inside the rehearsal sandbox gets no
  keeper: its keys live only in the sandbox transaction, which the keeper's
  own connection cannot see (`coding-loop/FR-378`).
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Loop.Store.Lease

  @renew_every 30_000

  @doc "Starts the keeper of `loop_id` at `epoch`, linked to the caller; keys expire `stale_after` seconds after each renewal. `nil` inside the rehearsal sandbox."
  @spec start_link(String.t(), pos_integer(), pos_integer(), keyword()) :: pid() | nil
  def start_link(loop_id, epoch, stale_after, opts \\ []) do
    if Lagrange.Loop.Rehearsal.sandboxed?(),
      do: nil,
      else: spawn_keeper(loop_id, epoch, stale_after, opts)
  end

  defp spawn_keeper(loop_id, epoch, stale_after, opts) do
    every = Keyword.get(opts, :renew_every, @renew_every)
    carried = Lagrange.Owner.carry()

    spawn_link(fn ->
      Lagrange.Owner.adopt(carried)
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
