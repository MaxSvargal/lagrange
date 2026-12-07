defmodule Lagrange.Product.DomainsRowTest do
  @moduledoc "`platform/FR-333`, `platform/FR-334/S3`: the kernel reads the tenant's domains and defaults the endpoint host and origin check."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Product.Runtime

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_kernel

    identity do
      name("FR-333")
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

  defp config, do: Runtime.config(Product, :prod)

  defp endpoint_config, do: config()[:lagrange_kernel][@endpoint] || []

  describe "platform/FR-333/S1" do
    @describetag scenario: "platform/FR-333/S1"

    @tag subject: "platform/FR-333/S1"
    test "the first domain names the endpoint and the list is lower-cased" do
      with_env([{"LAGRANGE_DOMAINS", "Reelsberry.com, www.reelsberry.com,reelsberry.com"}])

      assert config()[:lagrange_web_kit][:domains] == ["reelsberry.com", "www.reelsberry.com"]

      assert endpoint_config()[:url] == [host: "reelsberry.com", port: 443, scheme: "https"]
    end

    @tag subject: "platform/FR-333/S1/an-unset-list-writes-nothing"
    test "an unset or blank list writes neither the domains nor a url" do
      refute Keyword.has_key?(config()[:lagrange_web_kit] || [], :domains)
      refute Keyword.has_key?(endpoint_config(), :url)

      with_env([{"LAGRANGE_DOMAINS", " "}])
      refute Keyword.has_key?(config()[:lagrange_web_kit] || [], :domains)
    end
  end

  describe "platform/FR-333/S2" do
    @describetag scenario: "platform/FR-333/S2"

    @tag subject: "platform/FR-333/S2"
    test "a set PHX_HOST wins the url host and the domains are unchanged" do
      with_env([
        {"LAGRANGE_DOMAINS", "Reelsberry.com, www.reelsberry.com"},
        {"PHX_HOST", "studio.reelsberry.com"}
      ])

      assert endpoint_config()[:url][:host] == "studio.reelsberry.com"
      assert config()[:lagrange_web_kit][:domains] == ["reelsberry.com", "www.reelsberry.com"]
    end
  end
end
