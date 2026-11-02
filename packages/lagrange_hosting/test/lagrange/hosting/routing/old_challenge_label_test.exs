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

  defmodule NewLabelOnly do
    @behaviour Lagrange.Verification.Resolver

    @impl true
    def cname_chain(_hostname), do: {:ok, []}

    @impl true
    def txt("_acme-challenge.shop.example.com"), do: {:ok, ["the-token"]}
    def txt(name), do: raise("asked #{name} after the match")
  end

  @tag scenario: "deployment/FR-121/S2"
  test "a record at the old challenge label still proves a hostname" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme"),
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

    assert {:error, {:no_proof, [cname: _, txt: {:txt_mismatch, published: 0}]}} =
             Verify.verify(%{registration | verification_token: "another"})
  end

  @tag scenario: "deployment/FR-121/S2"
  test "a record at the new label asks the old one nothing" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme"),
      Lagrange.Verification.Resolver => [implementation: NewLabelOnly]
    })

    registration = %DomainRegistration{
      kind: :custom,
      status: :pending,
      environment_id: Ash.UUID.generate(),
      hostname: "shop.example.com",
      verification_token: "the-token"
    }

    assert Verify.verify(registration) == {:ok, :txt}
  end
end
