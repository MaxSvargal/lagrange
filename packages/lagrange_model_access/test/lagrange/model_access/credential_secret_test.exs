defmodule Lagrange.ModelAccess.CredentialSecretTest do
  @moduledoc """
  `model-access/FR-011/S1` — a stored credential's value is never returned by
  the credential actions: only the provider, the funder, the status, and the
  fact that a secret is set.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.ModelAccess
  alias Lagrange.Platform.TestSupport.Generators

  @secret "sk-not-in-any-answer-#{:erlang.unique_integer([:positive])}"

  @moduletag given: [:tenant]
  setup %{tenant: tenant} do
    {alice, _} = Generators.Accounts.user()
    Generators.Accounts.membership(alice, tenant.id)
    scope = scope_for(tenant, alice)

    {:ok, credential} =
      ModelAccess.register_credential(
        %{tenant_ref: tenant.id, provider: "anthropic", secret: @secret, funding_source: :tenant},
        scope: scope
      )

    %{scope: scope, credential: credential}
  end

  @tag scenario: "model-access/FR-011/S1"
  @tag subject: "model-access/FR-011/S1/listed-credential-says-secret-set"
  test "the listed credential says a secret is set and never what it is", ctx do
    assert {:ok, [listed]} = ModelAccess.list_credentials(scope: ctx.scope)

    assert listed.provider == "anthropic"
    assert listed.funding_source == :tenant
    assert listed.status == :active
    refute is_nil(listed.secret)

    refute discloses_secret?(listed)
  end

  @tag scenario: "model-access/FR-011/S1"
  @tag subject: "model-access/FR-011/S1/registration-s-own-return-value"
  test "registration's own return value does not carry the value back", ctx do
    refute discloses_secret?(ctx.credential)
  end

  @tag scenario: "model-access/FR-011/S1"
  @tag subject: "model-access/FR-011/S1/rotation-does-not-return-secret"
  test "rotation does not return the secret it just wrote", ctx do
    rotated = "sk-rotated-#{:erlang.unique_integer([:positive])}"

    assert {:ok, credential} =
             ModelAccess.rotate_credential(ctx.credential, %{secret: rotated}, scope: ctx.scope)

    assert credential.status == :active
    refute discloses_secret?(credential)
    refute rendered(credential) =~ rotated
  end

  @tag scenario: "model-access/FR-011/S1"
  @tag subject: "model-access/FR-011/S1/revocation-does-not-return-secret"
  test "revocation does not return the secret", ctx do
    assert {:ok, credential} = ModelAccess.revoke_credential(ctx.credential, scope: ctx.scope)

    assert credential.status == :revoked
    refute discloses_secret?(credential)
  end

  defp discloses_secret?(record), do: rendered(record) =~ @secret

  defp rendered(term), do: inspect(term, limit: :infinity, structs: true)
end
