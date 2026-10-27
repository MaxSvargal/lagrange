defmodule Lagrange.Engine.Test.Generators.Accounts do
  @moduledoc "The platform package's account generators under the engine package's generator namespace."

  @target Lagrange.Platform.TestSupport.Generators.Accounts

  for {fun, arity} <- @target.__info__(:functions) do
    args = Macro.generate_arguments(arity, __MODULE__)
    def unquote(fun)(unquote_splicing(args)), do: apply(@target, unquote(fun), unquote(args))
  end
end
