defmodule Lagrange.Product.Verifiers.Integrations do
  @moduledoc """
  Each declared provider names a direction the platform or the product
  declares, and its adapter implements `Lagrange.Integrations.Provider`; each
  declared direction is the product's own and its adapter implements
  `Lagrange.Integrations.Direction` (`platform/FR-295`). `deliver/2` is
  required only of a provider of a delivered direction (`platform/FR-362`). Checked after the
  product compiles, so the adapters may be compiled after it.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.{Direction, Provider}
  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    entities = Verifier.get_entities(dsl, [:integrations])
    directions = for %Direction{} = direction <- entities, do: direction
    providers = for %Provider{} = provider <- entities, do: provider
    known = Lagrange.Integrations.kernel_direction_names() ++ Enum.map(directions, & &1.name)

    called =
      for %{use: :call, name: name} <- Lagrange.Integrations.kernel_directions() ++ directions,
          do: name

    errors =
      Enum.flat_map(directions, &direction_errors(dsl, &1)) ++
        Enum.flat_map(providers, &provider_errors(dsl, &1, known, called))

    Support.verdict(errors)
  end

  defp direction_errors(dsl, %Direction{name: name, adapter: adapter} = direction) do
    path = [:integrations, name]

    if name in Lagrange.Integrations.kernel_direction_names() do
      [
        Support.error(
          dsl,
          path,
          direction,
          "the direction #{inspect(name)} is the platform's own; name it without declaring"
        )
      ]
    else
      for missing <- missing(adapter, Lagrange.Integrations.Direction, []) do
        Support.error(
          dsl,
          path,
          direction,
          "direction #{inspect(name)}'s adapter #{inspect(adapter)} #{missing}"
        )
      end
    end
  end

  defp provider_errors(dsl, %Provider{name: name, adapter: adapter} = provider, known, called) do
    path = [:integrations, name]

    direction =
      if provider.direction in known,
        do: [],
        else: [
          Support.error(
            dsl,
            path,
            provider,
            "provider #{inspect(name)} names the direction #{inspect(provider.direction)}, which is not declared"
          )
        ]

    direction ++
      for missing <-
            missing(adapter, Lagrange.Integrations.Provider, delivers(provider.direction, called)) do
        Support.error(
          dsl,
          path,
          provider,
          "provider #{inspect(name)}'s adapter #{inspect(adapter)} #{missing}"
        )
      end
  end

  defp delivers(direction, called), do: if(direction in called, do: [], else: [deliver: 2])

  defp missing(adapter, behaviour, required) do
    case Code.ensure_compiled(adapter) do
      {:module, _} ->
        optional = behaviour.behaviour_info(:optional_callbacks) -- required

        for {function, arity} = callback <- behaviour.behaviour_info(:callbacks),
            callback not in optional,
            not function_exported?(adapter, function, arity),
            do: "lacks #{function}/#{arity}"

      {:error, _reason} ->
        ["is no module"]
    end
  end
end
