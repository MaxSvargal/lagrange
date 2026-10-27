defmodule LagrangeApp.Env do
  @moduledoc """
  The product's OS variable reader (`testing/FR-056`): `System.get_env/2`,
  over the calling test's `with_env` when `config :lagrange_app, test_kit: true`
  is set at compile time.
  """

  if Application.compile_env(:lagrange_app, :test_kit, false) and
       Code.ensure_loaded?(LagrangeTestKit.Env) do
    @kit LagrangeTestKit.Env
    @doc "The OS variable `name`, else `default`."
    def get(name, default \\ nil), do: apply(@kit, :get, [name, default])
  else
    @doc "The OS variable `name`, else `default`."
    def get(name, default \\ nil), do: System.get_env(name, default)
  end
end
