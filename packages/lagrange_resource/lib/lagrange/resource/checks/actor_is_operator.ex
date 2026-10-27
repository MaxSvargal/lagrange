defmodule Lagrange.Resource.Checks.ActorIsOperator do
  @moduledoc """
  Asks the `operator_check` of `config :lagrange_resource, :operator_access`
  whether the actor is an operator, read when the policy runs
  (`platform/FR-004`, `engine/FR-442`).
  """
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(opts), do: check().describe(opts)

  @impl true
  def match?(actor, context, opts), do: check().match?(actor, context, opts)

  defp check, do: Lagrange.Resource.operator_access(:operator_check)
end
