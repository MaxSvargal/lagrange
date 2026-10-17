defmodule Axonn.Engine.Gate.Answering do
  @moduledoc """
  `Gate.:answer`: records a decision for an open gate and resumes its run
  (`api/FR-005`). A gate whose declaration names an `answer` is the product's
  to record (`agents/FR-392`); it answers `:decide` for a decision it leaves
  to the gate. The resumed run is in the result's `__metadata__.run`.
  """
  use Ash.Resource.ManualUpdate

  alias Axonn.Engine.Gates
  alias Axonn.Engine.Pipelines
  alias Axonn.Engine.Run.Request.Refused

  @impl true
  def update(changeset, _opts, context) do
    gate = changeset.data
    decision = Ash.Changeset.get_argument(changeset, :decision)

    with {:ok, scope} <- Axonn.Scope.for_tenant(gate.tenant_id, actor: context.actor),
         {:ok, run} <- answer(gate, decision, scope),
         {:ok, gate} <- Axonn.Engine.get_gate(gate.id, scope: scope) do
      {:ok, Ash.Resource.put_metadata(gate, :run, run)}
    else
      {:error, reason} -> {:error, Refused.exception(reason: reason)}
    end
  end

  defp answer(gate, decision, scope) do
    case Pipelines.gate_answer(gate.kind) do
      {module, function} ->
        answered(apply(module, function, [gate, decision, scope]), gate, decision, scope)

      nil ->
        Gates.decide(gate.id, decision, scope: scope)
    end
  end

  defp answered(:decide, gate, decision, scope),
    do: Gates.decide(gate.id, decision, scope: scope)

  defp answered(outcome, _gate, _decision, _scope), do: outcome
end
