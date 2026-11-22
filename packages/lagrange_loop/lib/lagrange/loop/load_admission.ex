defmodule Lagrange.Loop.LoadAdmission do
  @moduledoc """
  Whether a new coder turn may start on a machine that runs turns already
  (`coding-loop/FR-412`): not while the one-minute load is over
  `load_per_core` times the cores, half that while a proof runs
  (`coding-loop/FR-413`) or a heavy run is aged (`coding-loop/FR-605`), and
  half once when both hold. With no turn running, or every machine slot
  taken, it does not ask. The load is net of the share of CPU time the
  hypervisor stole since the previous reading (`coding-loop/FR-523`). The wait is the hold `load:<turns dir>`, which
  status shows with the load and the bound and which lifts once the load
  falls.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{HostProfile, TurnSlots}
  alias Lagrange.Loop.Store.Hold

  @prefix "load:"
  @refresh_s 60

  @doc """
  Whether a turn may take a slot of `machine` (`{dir, lanes}` or `nil`)
  under `per_core` (`nil` for no check), reading the load with `reader`
  (default `HostProfile.reading/0`).
  """
  @spec admit?({Path.t(), pos_integer() | nil} | nil, number() | nil, (-> map()) | nil) ::
          boolean()
  def admit?(nil, _per_core, _reader), do: true
  def admit?(_machine, nil, _reader), do: true

  def admit?({dir, lanes}, per_core, reader) do
    running = TurnSlots.count(dir)

    if running == 0 or (lanes != nil and running >= lanes) do
      true
    else
      reading = (reader || (&HostProfile.reading/0)).()
      %{load: load, bound: bound, over: over} = measure(per_core, reading)

      if over do
        hold(
          dir,
          "waiting: load #{figure(load)} over #{figure(bound)}#{aged(Map.get(reading, :aged))}",
          bound
        )

        false
      else
        lift(dir)
        true
      end
    end
  end

  @doc """
  The load of `reading` net of steal against the bound `per_core` gives
  (halved while a proof runs or a heavy run is aged): `%{load, bound, over}`.
  A light gate check waits on the same `over` (`coding-loop/FR-673`).
  """
  @spec measure(number(), map()) :: %{load: float(), bound: float(), over: boolean()}
  def measure(per_core, reading) do
    aged = Map.get(reading, :aged)
    bound = per_core * reading.cores / if(reading.proof or aged != nil, do: 2, else: 1)
    load = reading.load * (1 - Map.get(reading, :steal, 0))
    %{load: load, bound: bound, over: load > bound}
  end

  defp aged(nil), do: ""
  defp aged(%{"id" => id, "waited" => waited}), do: ", heavy run #{id} aged #{waited} s"

  defp hold(dir, reason, bound) do
    target = @prefix <> dir

    case active(target) do
      [] ->
        place(target, reason, bound)

      [%{reason: ^reason} | _] ->
        :ok

      [hold | _] = holds ->
        if DateTime.diff(DateTime.utc_now(), hold.inserted_at) >= @refresh_s do
          Enum.each(holds, &Ash.update!(&1, %{lifted_by: "loop"}, action: :lift))
          place(target, reason, bound)
        end
    end
  end

  defp place(target, reason, bound) do
    Ash.create!(
      Hold,
      %{
        target: target,
        reason: reason,
        by: "loop",
        lifts: "itself when the load falls to #{figure(bound)}"
      },
      action: :place
    )
  end

  defp lift(dir) do
    Enum.each(active(@prefix <> dir), &Ash.update!(&1, %{lifted_by: "loop"}, action: :lift))
  end

  defp active(target) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == ^target)
    |> Ash.read!()
  end

  defp figure(x) do
    x |> Kernel./(1) |> :erlang.float_to_binary(decimals: 1) |> String.replace_suffix(".0", "")
  end
end
