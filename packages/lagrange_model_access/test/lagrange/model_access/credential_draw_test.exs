defmodule Lagrange.ModelAccess.CredentialDrawTest do
  @moduledoc """
  `verification/FR-017`: the derived suites draw a `Credential` although its
  `secret` type, `AshSandbox.EncryptedSecret`, implements no generator; the kit
  draws it from its underlying string type.
  """
  # guards: a derived seed or input of an AshSandbox.EncryptedSecret attribute raises "generator/1 unimplemented"
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Examples.{Generated, Generator, Given}
  alias Lagrange.ModelAccess.Credential

  @tag subject: "Lagrange.ModelAccess.Credential/an-encrypted-secret-draws-from-its-string-type"
  test "an encrypted secret draws non-blank strings the type casts" do
    for value <- AshSandbox.EncryptedSecret |> Generator.of([]) |> Enum.take(50) do
      assert {:ok, ^value} = AshSandbox.EncryptedSecret.cast_input(value, [])
      assert value != ""
    end
  end

  @tag subject: "Lagrange.ModelAccess.Credential/an-action-accepting-a-secret-builds-its-base"
  test "an action accepting the secret builds its base input" do
    assert %{secret: secret} = Generated.input(Credential, :rotate)
    assert is_binary(secret) and secret != ""
    refute match?({:unbuildable, _}, Generated.base(Credential, :rotate))
  end

  @tag given: [:tenant]
  @tag subject: "Lagrange.ModelAccess.Credential/a-seeded-credential-holds-a-drawn-secret"
  test "a seeded credential holds a drawn secret", %{tenant: tenant} do
    row = Given.seed(Credential, %{}, tenant)

    assert row.tenant_ref == tenant.id
    assert is_binary(row.secret) and row.secret != ""
    assert %{secret: secret} = Ash.get!(Credential, row.id, authorize?: false)
    assert secret == row.secret
  end
end
