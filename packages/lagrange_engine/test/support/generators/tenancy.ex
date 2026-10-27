defmodule Lagrange.Engine.Test.Generators.Tenancy do
  @moduledoc "The platform package's tenancy generators under the engine package's generator namespace."

  @target Lagrange.Platform.TestSupport.Generators.Tenancy

  for {fun, arity} <- @target.__info__(:functions) do
    args = Macro.generate_arguments(arity, __MODULE__)
    def unquote(fun)(unquote_splicing(args)), do: apply(@target, unquote(fun), unquote(args))
  end
end
