if Mix.env() == :test do
  defmodule Lagrange.Examples.Info do
    @moduledoc "Reads a companion's subject and examples, and builds subject keys (`verification/FR-001`)."
    @moduledoc tier: :internal

    @doc false
    @spec companion?(module()) :: boolean()
    def companion?(module) do
      Code.ensure_loaded?(module) and function_exported?(module, :__lagrange_examples__, 0)
    end

    @doc false
    @spec subject(module()) :: {module(), atom()} | module()
    def subject(companion), do: companion.__lagrange_examples__().subject

    @doc false
    @spec examples(module()) :: [map()]
    def examples(companion), do: companion.__lagrange_examples__().examples

    @doc "Example `name`: its description merged with its runtime field values."
    @spec example(module(), atom()) :: map()
    def example(companion, name) do
      meta =
        Enum.find(examples(companion), &(&1.name == name)) ||
          raise ArgumentError, "#{inspect(companion)} has no example #{inspect(name)}"

      Map.put(meta, :values, companion.__lagrange_example__(name))
    end

    @doc "The product module a companion's tenants and actors come from (`verification/FR-1233`)."
    @spec product(module()) :: module()
    def product(companion) do
      named =
        if function_exported?(companion, :__lagrange_product__, 0),
          do: companion.__lagrange_product__()

      Lagrange.Examples.Product.impl(named)
    end

    @doc "The key of a declaration, or of one of its examples."
    @spec key({module(), atom()} | module()) :: String.t()
    def key({module, name}), do: "#{inspect(module)}.#{name}"
    def key(module) when is_atom(module), do: inspect(module)

    @doc false
    @spec key({module(), atom()} | module(), atom()) :: String.t()
    def key(subject, example), do: "#{key(subject)}/#{example}"
  end
end
