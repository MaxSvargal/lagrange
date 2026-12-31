defmodule LagrangeTestKit.Switch do
  @moduledoc """
  The compile switches a product's readers consult (`testing/FR-056`): under
  `:test`, a product on `lagrange_app` must set `config :lagrange_app, test_kit: true`,
  and one that builds `lagrange_resource` as a dependency
  `config :lagrange_resource, test_kit: true`, or its readers never see a test's overlay.
  """
  @moduledoc tier: :internal

  @reader Lagrange.Config

  @doc false
  @spec check!() :: :ok
  def check! do
    if test?() do
      if Application.spec(:lagrange_app) != nil and
           Application.get_env(:lagrange_app, :test_kit) != true,
         do: refuse!(:lagrange_app)

      if Code.ensure_loaded?(@reader) and not apply(@reader, :overlay?, []),
        do: refuse!(:lagrange_resource)
    end

    :ok
  end

  defp refuse!(app) do
    raise ArgumentError, """
    the kit's cases need the readers' test switch, which is off.
    Add to config/test.exs:

        config #{inspect(app)}, test_kit: true
    """
  end

  defp test?,
    do: Code.ensure_loaded?(Mix) and function_exported?(Mix, :env, 0) and Mix.env() == :test
end
