defmodule LagrangeApp.Config do
  @moduledoc """
  The product's configuration reader (`testing/FR-056`): `Application.get_env/3`,
  over the calling test's `with_config` when `config :lagrange_app, test_kit: true`
  is set at compile time.
  """

  if Application.compile_env(:lagrange_app, :test_kit, false) and
       Code.ensure_loaded?(LagrangeTestKit.Config) do
    @kit LagrangeTestKit.Config
    @doc "The value of `key` in `app`'s environment, else `default`."
    def get_env(app, key, default \\ nil), do: apply(@kit, :get_env, [app, key, default])
  else
    @doc "The value of `key` in `app`'s environment, else `default`."
    def get_env(app, key, default \\ nil), do: Application.get_env(app, key, default)
  end
end
