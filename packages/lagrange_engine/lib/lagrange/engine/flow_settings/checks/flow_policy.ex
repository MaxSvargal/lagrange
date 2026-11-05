defmodule Lagrange.Engine.FlowSettings.Checks.FlowPolicy do
  @moduledoc """
  Authorizes a settings row through the check its flow's `settings` section
  names (`engine/FR-552`). A flow that names none lets its tenant read and
  no one write; an operator passes before this check.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Engine.Flow.Info

  @impl true
  def describe(_opts), do: "the flow's settings policy allows it"

  @impl true
  def match?(actor, %{subject: subject} = context, opts) do
    case policy(flow(subject)) do
      {:ok, policy} -> policy.match?(actor, context, [])
      :none -> Keyword.get(opts, :read?, false)
    end
  end

  defp flow(%Ash.Changeset{} = changeset), do: Ash.Changeset.get_attribute(changeset, :flow)
  defp flow(%Ash.Query{} = query), do: query.arguments[:flow]
  defp flow(_subject), do: nil

  defp policy(nil), do: :none

  defp policy(flow) do
    with {:ok, module} <- Lagrange.Engine.Pipelines.fetch(flow),
         policy when not is_nil(policy) <- Info.settings_policy(module) do
      {:ok, policy}
    else
      _none -> :none
    end
  end
end
