defmodule Lagrange.ModelAccess.CredentialKeyCheckTest do
  @moduledoc "The doctor applies the rule the boot applies to the credential key (`platform/FR-073`)."
  # Sync: app_env, node_global -- the key is the node's application env, and the doctor writes a persistent term.
  use ExUnit.Case, async: false

  import LagrangeTestKit.State, only: [global_config: 2]

  alias Lagrange.Platform.Application, as: Platform
  alias Mix.Tasks.Lagrange.Doctor

  @check "Lagrange.ModelAccess.Extension.credential_key"
  @short Base.encode64(String.duplicate("k", 35))

  defp key(value), do: global_config(:ash_sandbox, [{AshSandbox.EncryptedSecret, key: value}])

  defp result, do: Enum.find(Platform.diagnose(), &(&1.check == @check))

  @tag scenario: "platform/FR-073/S5"
  @tag subject: "platform/FR-073/S5/credential-key-wrong-length"
  test "a key that decodes to the wrong length fails, without printing it" do
    key(@short)

    assert %{status: :fail, fix: fix} = result()
    assert fix =~ "got 35"
    assert fix =~ "SANDBOX_CREDENTIAL_KEY"
    refute fix =~ @short
  end

  @tag scenario: "platform/FR-073/S5"
  @tag subject: "platform/FR-073/S5/credential-key-not-base64"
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
    global_config(:ash_sandbox, [{AshSandbox.EncryptedSecret, []}])

    assert %{status: :ok} = result()
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-073/S5"
  @tag subject: "platform/FR-073/S5/doctor-prints-both-checks"
  test "mix lagrange.doctor reports the credential key and a removed module in one run",
       %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "lib"))

    File.write!(
      Path.join(root, "lib/shop.ex"),
      "defmodule Shop, do: def(kids, do: [Lagrange.Gone])\n"
    )

    key(@short)
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn ->
      assert catch_exit(Doctor.run(["--skip", "queues"])) == {:shutdown, 1}
    end)

    assert_received {:mix_shell, :info, ["fail " <> @check <> _]}
    assert_received {:mix_shell, :info, ["fail named_modules lib/shop.ex:1" <> _]}
  end
end
