# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.RetiringARetiredCredentialIsRefusedTest do
  @moduledoc """
  `declare-the-lifecycles` S2 — `ModelAccess.Credential.revoke`/`expire` on an
  already-retired credential must be refused.

  Before this change neither action carried a from-state guard: nothing
  stopped a caller revoking an already-revoked (or already-expired)
  credential, and the double write was silently accepted. `:revoked` and
  `:expired` are declared terminal (`credential.ex`'s `state_machine`
  block), so this exercises all four retire-after-retire combinations
  (`contract.yaml` S2).
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [tenant_opts: 2]

  @moduletag scenario: "Lagrange.Hosting.Credentials/S2"

  alias Lagrange.ModelAccess

  defp register(tenant_ref) do
    ModelAccess.register_credential!(
      %{
        tenant_ref: tenant_ref,
        provider: "anthropic",
        secret: "sk-ant-s2-#{System.unique_integer([:positive])}",
        funding_source: :tenant
      },
      tenant_opts(tenant_ref, :normal_actor)
    )
  end

  for {first, second} <- [
        {:revoke, :revoke},
        {:revoke, :expire},
        {:expire, :expire},
        {:expire, :revoke}
      ] do
    test "a credential #{first}d cannot then be #{second}d" do
      tenant_ref = "tenant-s2-#{System.unique_integer([:positive])}"
      credential = register(tenant_ref)
      scope = tenant_opts(tenant_ref, :normal_actor)

      {retired, expected_status} =
        case unquote(first) do
          :revoke -> {ModelAccess.revoke_credential!(credential, scope), :revoked}
          :expire -> {ModelAccess.expire_credential!(credential, scope), :expired}
        end

      assert retired.status == expected_status

      result =
        case unquote(second) do
          :revoke -> ModelAccess.revoke_credential(retired, scope)
          :expire -> ModelAccess.expire_credential(retired, scope)
        end

      assert {:error, _} = result,
             """
             A #{unquote(first)}d credential was successfully #{unquote(second)}d.

             Retirement is meant to be terminal: a caller re-retiring an
             already-retired credential is exactly the write this scenario
             exists to refuse.
             """
    end
  end
end
