defmodule Lagrange.Resource.Verification.Info do
  @moduledoc "Reads a resource's `verification` section (`verification/FR-002`)."
  @moduledoc tier: :public

  alias Lagrange.Resource.Verification.{
    Commutes,
    Conserves,
    Ensures,
    Golden,
    Outcomes,
    Requires,
    State,
    Transition,
    Untested
  }

  @doc "Every `outcomes` entry."
  @spec outcomes(module() | map()) :: [%Outcomes{}]
  def outcomes(resource), do: entities(resource, Outcomes)

  @doc "The declared outcomes of `action`, or nil."
  @spec outcomes(module() | map(), atom()) :: [term()] | nil
  def outcomes(resource, action) do
    Enum.find_value(outcomes(resource), &(&1.action == action && &1.outcomes))
  end

  @doc "Every `requires` entry."
  @spec requires(module() | map()) :: [%Requires{}]
  def requires(resource), do: entities(resource, Requires)

  @doc "Every `ensures` entry."
  @spec ensures(module() | map()) :: [%Ensures{}]
  def ensures(resource), do: entities(resource, Ensures)

  @doc "Every `untested` entry."
  @spec untested(module() | map()) :: [%Untested{}]
  def untested(resource), do: entities(resource, Untested)

  @doc "The untested reason of `action`, or nil."
  @spec untested(module() | map(), atom()) :: String.t() | nil
  def untested(resource, action) do
    Enum.find_value(untested(resource), &(&1.action == action && &1.reason))
  end

  @doc "Every `golden` form."
  @spec goldens(module() | map()) :: [%Golden{}]
  def goldens(resource), do: entities(resource, Golden)

  @doc "Every `commutes` and `conserves` law."
  @spec relations(module() | map()) :: [%Commutes{} | %Conserves{}]
  def relations(resource), do: entities(resource, Commutes) ++ entities(resource, Conserves)

  @doc "Every named `state`."
  @spec states(module() | map()) :: [%State{}]
  def states(resource), do: entities(resource, State)

  @doc "The attributes of state `name`, or nil."
  @spec state(module() | map(), atom()) :: keyword() | nil
  def state(resource, name),
    do: Enum.find_value(states(resource), &(&1.name == name && &1.attributes))

  @doc "Every declared `transition`."
  @spec transitions(module() | map()) :: [%Transition{}]
  def transitions(resource), do: entities(resource, Transition)

  @doc "Whether `resource` uses the extension."
  @spec verified?(module()) :: boolean()
  def verified?(resource) do
    Code.ensure_loaded?(resource) and function_exported?(resource, :spark_dsl_config, 0) and
      Lagrange.Resource.Verification in Spark.extensions(resource)
  end

  defp entities(resource, struct) do
    resource
    |> Spark.Dsl.Extension.get_entities([:verification])
    |> Enum.filter(&is_struct(&1, struct))
  end
end
