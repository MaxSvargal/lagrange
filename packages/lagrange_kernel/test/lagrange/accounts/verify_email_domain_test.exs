defmodule Lagrange.Accounts.VerifyEmailDomainTest do
  use ExUnit.Case, async: true

  alias Lagrange.Accounts.EmailDomainClaim
  alias Lagrange.Accounts.VerifyEmailDomain

  @claim %EmailDomainClaim{domain: "example.com", verification_token: "the-token"}

  defp published(zone), do: fn name -> {:ok, Map.get(zone, name, [])} end

  @tag scenario: "platform/FR-083/S3"
  test "a record at the old label still proves a domain, and at no other label" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      Lagrange.Platform => [product_name: "Acme"]
    })

    assert VerifyEmailDomain.verify(
             @claim,
             published(%{"_acme-join.example.com" => ["the-token"]})
           ) == :ok

    assert VerifyEmailDomain.verify(
             @claim,
             published(%{"_axonn-join.example.com" => ["the-token"]})
           ) == :ok

    assert {:error, {:txt_mismatch, published: 0}} =
             VerifyEmailDomain.verify(
               @claim,
               published(%{"_acme-challenge.example.com" => ["the-token"]})
             )
  end
end
