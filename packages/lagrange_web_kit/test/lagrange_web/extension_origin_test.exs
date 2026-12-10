defmodule LagrangeWeb.ExtensionOriginTest do
  @moduledoc "`platform/FR-334/S3`: the web kit writes the listed-origin check for an endpoint that sets none."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Product.Runtime

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_web_kit

    identity do
      name("FR-334")
      currency(:usd)
    end
  end

  @endpoint Lagrange.Platform.Kernel

  @base [
    {"LAGRANGE_BASE_URL", "https://example.test"},
    {"LAGRANGE_IDENTITY_FROM", "Example <noreply@example.test>"},
    {"LAGRANGE_TOKEN_SIGNING_SECRET", "not-a-secret"},
    {"LAGRANGE_DEIDENTIFICATION_KEY", "not-a-key"},
    {"LAGRANGE_SECRET_KEY", "BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc="},
    {"DATABASE_URL", "ecto://u:p@localhost/x"},
    {"SECRET_KEY_BASE", String.duplicate("k", 64)}
  ]

  setup do
    with_config(:lagrange_web_kit, endpoint: @endpoint)
    with_env(@base ++ [{"LAGRANGE_DOMAINS", nil}, {"PHX_HOST", nil}])
  end

  defp endpoint_config, do: Runtime.config(Product, :dev)[:lagrange_kernel][@endpoint] || []

  describe "platform/FR-334/S3" do
    @describetag scenario: "platform/FR-334/S3"

    @tag subject: "platform/FR-334/S3"
    test "a product with no check_origin gets the listed-origin check and one with its own keeps it" do
      with_env([{"LAGRANGE_DOMAINS", "shop.test,www.shop.test"}])

      assert endpoint_config()[:check_origin] == {LagrangeWebKit.Origin, :listed?, [@endpoint]}

      own = {Lagrange.Hosting.Routing.Origin, :valid?, []}
      with_config(:lagrange_kernel, %{@endpoint => [check_origin: own]})

      refute Keyword.has_key?(endpoint_config(), :check_origin)
    end

    @tag subject: "platform/FR-334/S3/no-domains"
    test "without domains nothing is written, and never false" do
      refute Keyword.has_key?(endpoint_config(), :check_origin)
    end

    @tag subject: "platform/FR-334/S3/own-forms"
    test "an endpoint's own check_origin may take each form Phoenix accepts" do
      spec =
        Enum.find_value(Lagrange.Extension.get(LagrangeWeb.Extension, :config_keys), fn
          {_app, @endpoint, schema} -> Lagrange.Product.Names.schema(schema[:check_origin])
          _other -> nil
        end)

      for value <- [false, true, ["//localhost"], {LagrangeWebKit.Origin, :listed?, [@endpoint]}],
          do: assert({:ok, _} = Spark.Options.validate([check_origin: value], check_origin: spec))
    end
  end
end
