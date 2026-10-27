defmodule Lagrange.Resource.Checks.RecentSecondFactor do
  @moduledoc """
  Asks the `step_up_check` of `config :lagrange_resource, :operator_access`
  whether the actor confirmed a second factor recently, read when the policy
  runs (`platform/FR-004`, `operators/FR-008`).
  """
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(opts), do: check().describe(opts)

  @impl true
  def match?(actor, context, opts), do: check().match?(actor, context, opts)

  defp check, do: Lagrange.Resource.operator_access(:step_up_check)
end
