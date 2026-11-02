defmodule Lagrange.Accounts.VerifyEmailDomainTest do
  use ExUnit.Case, async: true

  alias Lagrange.Accounts.EmailDomainClaim
  alias Lagrange.Accounts.VerifyEmailDomain

  @claim %EmailDomainClaim{domain: "example.com", verification_token: "the-token"}

  defp published(zone), do: fn name -> {:ok, Map.get(zone, name, [])} end

  @tag scenario: "platform/FR-083/S3"
  test "a record at the old label still proves a domain, and at no other label" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme")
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

  @tag subject: "platform/FR-083/a-match-at-the-new-label-asks-no-further"
  test "a match at the new label asks no further, and a refusal is the new label's" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme")
    })

    only_new = fn
      "_acme-join.example.com" -> {:ok, ["the-token"]}
      name -> flunk("asked #{name} after the match")
    end

    assert VerifyEmailDomain.verify(@claim, only_new) == :ok

    new_refuses = fn
      "_acme-join.example.com" -> {:ok, ["other"]}
      _old -> {:error, :nxdomain}
    end

    assert {:error, {:txt_mismatch, published: 1}} = VerifyEmailDomain.verify(@claim, new_refuses)
  end
end
