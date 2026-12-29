defmodule Lagrange.Loop.LoadAdmission do
  @moduledoc """
  Whether a new turn may take a slot of a machine: only while the machine
  has room (`Lagrange.Loop.Room`, `coding-loop/FR-1922`). The wait is the
  hold `load:<turns dir>`, which status shows with its reason and which
  lifts once there is room.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Room
  alias Lagrange.Loop.Store.Hold

  @prefix "load:"
  @refresh_s 60

  @doc """
  `:ok` when a turn may take a slot of `machine` (`{dir, lanes}` or `nil`),
  else `{:wait, reason}` naming what holds it; `opts` go to
  `Room.check/1`.
  """
  @spec check({Path.t(), pos_integer() | nil} | nil, keyword()) :: :ok | {:wait, String.t()}
  def check(nil, _opts), do: :ok

  def check({dir, _lanes}, opts) do
    case Room.check(opts) do
      :ok ->
        lift(dir)
        :ok

      {:wait, reason} ->
        hold(dir, reason)
        {:wait, reason}
    end
  end

  @doc """
  Whether the hold `load:<dir>` stands no more (`coding-loop/FR-885`): none
  is active, or the machine has room now, which lifts it.
  """
  @spec lifted?(Path.t(), keyword()) :: boolean()
  def lifted?(dir, opts \\ []), do: active(@prefix <> dir) == [] or check({dir, nil}, opts) == :ok

  @doc """
  The load of `reading` against the bound `per_core` gives on the cores the
  provider leaves (`cores/1`, halved while a proof runs or a heavy run is aged): `%{load, bound, over}`.
  A light gate check waits on the same `over` (`coding-loop/FR-673`).
  """
  @spec measure(number(), map()) :: %{load: float(), bound: float(), over: boolean()}
  def measure(per_core, reading) do
    aged = Map.get(reading, :aged)
    bound = per_core * cores(reading) / if(reading.proof or aged != nil, do: 2, else: 1)
    %{load: reading.load, bound: bound, over: reading.load > bound}
  end

  @doc "The cores of `reading` less those stolen, at least one (`coding-loop/FR-523`)."
  @spec cores(map()) :: number()
  def cores(reading), do: max(reading.cores * (1 - Map.get(reading, :steal, 0)), 1)

  defp hold(dir, reason) do
    target = @prefix <> dir

    case active(target) do
      [] ->
        place(target, reason)

      [%{reason: ^reason} | _] ->
        :ok

      [hold | _] = holds ->
        if DateTime.diff(DateTime.utc_now(), hold.inserted_at) >= @refresh_s do
          Enum.each(holds, &Ash.update!(&1, %{lifted_by: "loop"}, action: :lift))
          place(target, reason)
        end
    end
  end

  defp place(target, reason) do
    Ash.create!(
      Hold,
      %{target: target, reason: reason, by: "loop", lifts: "itself when the machine has room"},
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
end
