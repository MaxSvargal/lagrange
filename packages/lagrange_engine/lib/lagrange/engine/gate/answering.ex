defmodule Lagrange.Engine.Gate.Answering do
  @moduledoc """
  `Gate.:answer`: decides an open gate by the decision's `"action"`, or its
  first declared action, and resumes its run (`api/FR-005`). The resumed run
  is in the result's `__metadata__.run`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.ManualUpdate

  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Port.AgentRuns.Refused

  @impl true
  def update(changeset, _opts, context) do
    gate = changeset.data
    decision = Ash.Changeset.get_argument(changeset, :decision)

    with {:ok, scope} <- Lagrange.Scope.for_tenant(gate.tenant_id, actor: context.actor),
         {:ok, run} <- answer(gate, decision, scope),
         {:ok, gate} <- Lagrange.Engine.get_gate(gate.id, scope: scope) do
      {:ok, Ash.Resource.put_metadata(gate, :run, run)}
    else
      {:error, reason} -> {:error, Refused.run_not_started(reason)}
    end
  end

  defp answer(gate, decision, scope) do
    {action, inputs} = Map.pop(decision, "action")
    Gates.decide(gate.id, action, inputs, scope: scope)
  end
end
