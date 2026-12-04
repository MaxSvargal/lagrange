defmodule Lagrange.Product.HostEnvExampleTest do
  @moduledoc "`deployment/FR-283`: `Names.env_example/1` reads its variables from the name table."
  use ExUnit.Case, async: true

  alias Lagrange.Product.Names

  defmodule Settings do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys do
      [
        {:lagrange_kernel, __MODULE__,
         [
           added: [type: :string, variable: "LAGRANGE_FR283_ADDED", required_in: [:prod]],
           optional: [type: :string, variable: "LAGRANGE_FR283_OPTIONAL"],
           test_only: [type: :string, variable: "LAGRANGE_FR283_TEST", not_in: [:prod]]
         ]}
      ]
    end
  end

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_kernel

    identity do
      name("FR-283")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Product.HostEnvExampleTest.Settings)
    end
  end

  @tag scenario: "deployment/FR-283/S1"
  test "a new required variable appears under its extension, marked required in prod" do
    example = Names.env_example(Product)

    assert example =~
             "\n# Lagrange.Product.HostEnvExampleTest.Settings\n" <>
               "# required in prod\nLAGRANGE_FR283_ADDED=\nLAGRANGE_FR283_OPTIONAL=\n"

    refute example =~ "LAGRANGE_FR283_TEST"
  end
end
