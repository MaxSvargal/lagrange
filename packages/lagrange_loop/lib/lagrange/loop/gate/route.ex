defmodule Lagrange.Loop.Gate.Route do
  @moduledoc """
  Where a loop task gate runs (`coding-loop/FR-723` as `coding-loop/FR-1891`
  replaces its rule, design D2): the seats `Gatehouse.HeavyRun.Remote.seats/1`
  gives for the worktree, decided by `Gatehouse.HeavyRun.Route.decide/4`: a
  remote seat with room takes the run, and only an overflow, no seat with
  room, stays here. The local report carries the local seat's duration for
  the kind from its seat history, else from its passed gate runs, for the
  route line. A heavy kind (`prepush`, `coding-loop/FR-729`) counts the local
  heavy queue ahead of it, as the queue's admission does. No seats
  (`GATEHOUSE_LOCAL_ONLY=1` among them) is local with no line.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.{Remote, Seat}

  @type decision :: :local | {:remote, Remote.seat()}

  @doc "The decision for a run of `kind` in `dir` and its route line, nil with no seats."
  @spec choose(Path.t(), String.t()) :: {decision(), String.t() | nil}
  def choose(dir, kind) do
    case Remote.seats(dir) do
      [] ->
        {:local, nil}

      seats ->
        local = local(dir, kind)
        remotes = for seat <- seats, do: {seat, Remote.report(seat)}
        Gatehouse.HeavyRun.Route.decide(kind, local, ahead(kind, local), remotes)
    end
  end

  defp local(dir, kind) do
    report = Seat.report(dir)

    case Seat.duration(kind, dir) || Seat.duration(gate(kind), dir) do
      nil ->
        report

      duration ->
        Map.update(report, "durations", %{kind => duration}, &Map.put(&1, kind, duration))
    end
  end

  # A heavy kind run here joins the end of the local heavy queue
  # (`coding-loop/FR-729`); a precommit waits in no heavy queue
  # (`testing/FR-935`).
  defp ahead("mix precommit", _local), do: []
  defp ahead(_kind, local), do: for(run <- local["queued"] || [], do: run["kind"])

  defp gate("mix " <> gate), do: gate
  defp gate(kind), do: kind
end
