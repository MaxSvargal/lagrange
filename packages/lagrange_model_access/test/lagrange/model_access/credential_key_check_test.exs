defmodule Lagrange.ModelAccess.CredentialKeyCheckTest do
  @moduledoc "The doctor applies the rule the boot applies to the credential key (`platform/FR-073`)."
  # Sync: app_env, node_global -- the key is the node's application env and the doctor's
  # `Declaration.load!/0` writes a persistent term.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.Application, as: Platform

  @check "Lagrange.ModelAccess.Extension.credential_key"
  @short Base.encode64(String.duplicate("k", 35))

  setup do
    held = Application.get_env(:ash_sandbox, AshSandbox.EncryptedSecret)
    on_exit(fn -> Application.put_env(:ash_sandbox, AshSandbox.EncryptedSecret, held) end)
  end

  defp key(value), do: Application.put_env(:ash_sandbox, AshSandbox.EncryptedSecret, key: value)

  defp result, do: Enum.find(Platform.diagnose(), &(&1.check == @check))

  @tag scenario: "platform/FR-073/S4"
  @tag subject: "platform/FR-073/S4/credential-key-wrong-length"
  test "a key that decodes to the wrong length fails, without printing it" do
    key(@short)

    assert %{status: :fail, fix: fix} = result()
    assert fix =~ "got 35"
    assert fix =~ "SANDBOX_CREDENTIAL_KEY"
    refute fix =~ @short
  end

  @tag scenario: "platform/FR-073/S4"
  @tag subject: "platform/FR-073/S4/credential-key-not-base64"
  test "a key that is not Base64 fails, without printing it" do
    key("not base64 at all")

    assert %{status: :fail, fix: fix} = result()
    assert fix =~ "Base64"
    refute fix =~ "not base64 at all"
  end

  @tag scenario: "platform/FR-073/S2"
  @tag subject: "platform/FR-073/S2/credential-key-from-the-generator"
  test "what the host's generator produces passes" do
    {generated, 0} = System.shell("openssl rand -base64 32 | tr -d '\\n'")
    key(generated)

    assert %{status: :ok} = result()
  end

  @tag scenario: "platform/FR-073/S2"
  @tag subject: "platform/FR-073/S2/credential-key-unset"
  test "a release holding no key has nothing to check, as at boot" do
    Application.delete_env(:ash_sandbox, AshSandbox.EncryptedSecret)

    assert %{status: :ok} = result()
  end
end
