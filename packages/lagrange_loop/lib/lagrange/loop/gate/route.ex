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
  (`GATEHOUSE_LOCAL_ONLY=1` among them) is local with no line. A refused
  run compares the load per core here and on the seat (`coding-loop/FR-1503`).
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

  @doc "The fallback seat for `dir` other than `seat`, nil for none or when `seat` is one."
  @spec fallback(Path.t(), Remote.seat()) :: Remote.seat() | nil
  def fallback(dir, seat) do
    if not Gatehouse.HeavyRun.Route.fallback?(seat),
      do: Enum.find(Remote.seats(dir), &(Gatehouse.HeavyRun.Route.fallback?(&1) and &1 != seat))
  end

  @doc """
  The five-minute load per core here and on `seat`, `{here, there}`, when
  this host is the busier of the two (`coding-loop/FR-1503`), else nil.
  """
  @spec busier_here(Path.t(), Remote.seat()) :: {float(), float()} | nil
  def busier_here(dir, seat) do
    with here when is_number(here) <- per_core(Seat.report(dir)),
         {:ok, report} <- Remote.report(seat),
         there when is_number(there) and here > there <- per_core(report) do
      {here, there}
    else
      _ -> nil
    end
  end

  @doc "A seat report's `load` over its `cpus`, nil without both."
  @spec per_core(map()) :: float() | nil
  def per_core(%{"load" => load, "cpus" => cpus})
      when is_number(load) and is_number(cpus) and cpus > 0,
      do: load / cpus

  def per_core(_report), do: nil

  @doc "Whether `seat`, asked now and not from the report cache, is under its ceiling."
  @spec under_ceiling?(Remote.seat()) :: boolean()
  def under_ceiling?(seat) do
    Process.delete({Remote, :report, seat.name})

    match?(
      {:ok, %{"load" => load, "ceiling" => ceiling}}
      when is_number(load) and is_number(ceiling) and load < ceiling,
      Remote.report(seat)
    )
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
