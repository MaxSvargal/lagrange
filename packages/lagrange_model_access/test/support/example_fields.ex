defmodule Lagrange.ModelAccess.TestSupport.ExampleFields do
  @moduledoc """
  The fields of `Lagrange.ModelAccess` the derived suites draw from the models
  port rather than from their type (`verification/FR-017`): a tier binds a
  model the catalog carries on a provider the port accepts, a plan cap names an
  effort the port ranks. A string drawn from the type alone is refused by
  `Lagrange.Engine.Models.problems/1` before any policy decides.
  """

  alias Lagrange.Engine.Models
  alias Lagrange.ModelAccess.{Catalog, PlanCap, Tier}

  @doc """
  The fields of `resource` drawn here, each a generator or a value; empty for
  any other resource. A tier's model and provider are one binding, so both are
  the first the port accepts, as values: the kit draws each field on its own.
  """
  @spec fields(module()) :: %{optional(atom()) => StreamData.t(term()) | term()}
  def fields(Tier) do
    [{model, provider} | _accepted] = bindings()
    %{model: model, provider: provider}
  end

  def fields(PlanCap), do: %{max_effort: StreamData.member_of(Models.efforts())}
  def fields(_resource), do: %{}

  defp bindings do
    for model <- Enum.sort(Map.keys(Catalog.models())),
        provider <- Catalog.providers(),
        Models.check(model, provider) == :ok,
        do: {model, provider}
  end
end
