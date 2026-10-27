defmodule LagrangeApp.Port do
  @moduledoc """
  The product's port reader (`testing/FR-056`): the module that serves
  `port`, which is `default` unless the calling test bound a fake with
  `stub_port` or `expect_port` and `config :lagrange_app, test_kit: true` is set
  at compile time.
  """

  if Application.compile_env(:lagrange_app, :test_kit, false) and
       Code.ensure_loaded?(LagrangeTestKit.Ports) do
    @kit LagrangeTestKit.Ports
    @doc "The module serving `port`."
    def impl(port, default), do: apply(@kit, :impl, [port]) || default
  else
    @doc "The module serving `port`."
    def impl(_port, default), do: default
  end
end
