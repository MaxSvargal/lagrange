defmodule Lagrange.Engine.Port.EventView do
  @moduledoc """
  One event as the port delivers it.

  The contract names the **kinds** and their guarantees, not their payload
  shapes, so `payload` is a map this module does not interpret. What it does
  guarantee is `seq`: a per-run monotonic integer starting at 1.

  `seq` is what makes duplicates and cross-run deliveries at the replay/live join
  detectable: both copies of an event carry the same comparable number, and a
  missing one leaves a hole. Wall-clock time and arrival order cannot do that.
  Every adapter produces it, the fake included.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.RunEvent

  @enforce_keys [:run_id, :seq, :kind]
  defstruct [:id, :run_id, :seq, :kind, :stage_id, :payload, :occurred_at]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          run_id: String.t(),
          seq: pos_integer(),
          kind: atom(),
          stage_id: String.t() | nil,
          payload: map(),
          occurred_at: DateTime.t() | nil
        }

  @doc "Projects a persisted event onto the view the port promises."
  @spec from_event(RunEvent.t()) :: t()
  def from_event(%RunEvent{} = event) do
    %__MODULE__{
      id: event.id,
      run_id: event.run_id,
      seq: event.seq,
      kind: event.kind,
      stage_id: event.stage_id,
      payload: event.payload,
      occurred_at: event.occurred_at
    }
  end

  @doc """
  Builds a view from a live run event's data map.

  ⚠️ `kind` is normalised with `String.to_existing_atom/1` and an event naming
  an unknown kind is refused rather than converted. The data arrives from a
  process this one does not control; `String.to_atom/1` on it is an unbounded atom table keyed by whatever
  a publisher writes.
  """
  @spec from_data(map()) :: {:ok, t()} | :error
  def from_data(%{run_id: run_id, seq: seq, kind: kind} = data)
      when is_binary(run_id) and is_integer(seq) do
    with {:ok, kind} <- kind(kind) do
      {:ok,
       %__MODULE__{
         id: Map.get(data, :id),
         run_id: run_id,
         seq: seq,
         kind: kind,
         stage_id: Map.get(data, :stage_id),
         payload: Map.get(data, :payload) || %{},
         occurred_at: Map.get(data, :occurred_at)
       }}
    end
  end

  def from_data(_data), do: :error

  defp kind(kind) when is_atom(kind) do
    if kind in RunEvent.kinds(), do: {:ok, kind}, else: :error
  end

  defp kind(kind) when is_binary(kind) do
    case Enum.find(RunEvent.kinds(), &(to_string(&1) == kind)) do
      nil -> :error
      found -> {:ok, found}
    end
  end

  defp kind(_kind), do: :error
end
