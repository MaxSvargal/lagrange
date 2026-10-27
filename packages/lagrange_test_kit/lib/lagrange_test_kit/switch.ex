defmodule LagrangeTestKit.Switch do
  @moduledoc """
  The compile switch a product's readers consult (`testing/FR-056`): under
  `:test`, a product on `lagrange_app` must set `config :lagrange_app, test_kit: true`,
  or its readers never see a test's overlay.
  """
  @moduledoc tier: :internal

  @doc false
  @spec check!() :: :ok
  def check! do
    if test?() and Code.ensure_loaded?(LagrangeApp.Config) and
         Application.get_env(:lagrange_app, :test_kit) != true do
      raise ArgumentError, """
      the kit's cases need the readers' test switch, which is off.
      Add to config/test.exs:

          config :lagrange_app, test_kit: true
      """
    end

    :ok
  end

  defp test?,
    do: Code.ensure_loaded?(Mix) and function_exported?(Mix, :env, 0) and Mix.env() == :test
end
