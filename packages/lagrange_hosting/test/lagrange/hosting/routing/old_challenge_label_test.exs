defmodule Lagrange.Hosting.Routing.OldChallengeLabelTest do
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.Verify

  defmodule Zone do
    @behaviour Lagrange.Verification.Resolver

    @impl true
    def cname_chain(_hostname), do: {:ok, []}

    @impl true
    def txt("_axonn-challenge.shop.example.com"), do: {:ok, ["the-token"]}
    def txt(_name), do: {:ok, []}
  end

  @tag scenario: "deployment/FR-121/S2"
  test "a record at the old challenge label still proves a hostname" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      Lagrange.Platform => [product_name: "Acme"],
      Lagrange.Verification.Resolver => [implementation: Zone]
    })

    registration = %DomainRegistration{
      kind: :custom,
      status: :pending,
      environment_id: Ash.UUID.generate(),
      hostname: "shop.example.com",
      verification_token: "the-token"
    }

    assert Verify.challenge_name(registration) == "_acme-challenge.shop.example.com"
    assert Verify.verify(registration) == {:ok, :txt}
  end
end
