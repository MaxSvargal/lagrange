defmodule Lagrange.Engine.Test.PolicySnapshot do
  @moduledoc "A resource's policy set as strings two test runs can compare, through each check's own `describe/1`."

  @type policy :: %{condition: [String.t()], checks: [{atom(), String.t()}]}

  @spec snapshot(Ash.Resource.t()) :: [policy()]
  def snapshot(resource) do
    resource
    |> Ash.Policy.Info.policies()
    |> Enum.map(fn policy ->
      %{
        condition: Enum.map(policy.condition || [], &describe/1),
        checks: Enum.map(policy.policies || [], fn check -> {check.type, describe(check)} end)
      }
    end)
  end

  @spec authorizers(Ash.Resource.t()) :: [module()]
  def authorizers(resource), do: Ash.Resource.Info.authorizers(resource)

  defp describe(%{check_module: module, check_opts: opts}), do: module.describe(opts)
  defp describe({module, opts}), do: module.describe(opts)
  defp describe(other), do: inspect(other)
end
