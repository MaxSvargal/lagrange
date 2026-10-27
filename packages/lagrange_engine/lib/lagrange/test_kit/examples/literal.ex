if Mix.env() == :test do
  defmodule Lagrange.Examples.Literal do
    @moduledoc "The compile-time value of an `Lagrange.Examples` macro argument (`verification/FR-001`)."

    @doc false
    @spec value(Macro.t(), Macro.Env.t()) :: term()
    def value(ast, env), do: ast |> Code.eval_quoted([], env) |> elem(0)
  end
end
