defmodule LagrangeGen.EncapsulatedTest do
  @moduledoc "A product reaches an encapsulated library through the platform (`platform/FR-132`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias LagrangeGen.Encapsulated
  alias LagrangeGen.Encapsulated.Check

  @declared %{"lagrange_hosting" => [ExSandbox, AshSandbox], "lagrange_browser" => [ExSandbox]}

  defp product(root, files) do
    for {path, source} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), source)
    end

    root
  end

  @tag scenario: "platform/FR-132/S1"
  test "a call in lib fails the step naming the file, line, module and package", %{tmp_dir: root} do
    product(root, %{
      "lib/app/environments.ex" => """
      defmodule App.Environments do
        def runtime? do
          ExSandbox.Mechanism.Docker.runtime_available?()
        end
      end
      """,
      "apps/app_web/lib/app_web/messages.ex" => """
      defmodule AppWeb.Messages do
        @type status :: ExSandbox.Mechanism.status()
      end
      """
    })

    assert [
             %{
               file: "apps/app_web/lib/app_web/messages.ex",
               line: 2,
               module: "ExSandbox.Mechanism",
               package: "lagrange_hosting"
             },
             %{file: "lib/app/environments.ex", line: 3, module: "ExSandbox.Mechanism.Docker"}
           ] = Encapsulated.references(root, @declared)

    assert Check.blocking?()
    [_messages, finding] = Check.findings(root, @declared)

    assert Gatehouse.Finding.describe(finding) =~
             "lib/app/environments.ex:3: ExSandbox.Mechanism.Docker is lagrange_hosting's to call"
  end

  @tag scenario: "platform/FR-132/S2"
  test "a struct of the library built in a test is refused", %{tmp_dir: root} do
    product(root, %{
      "test/app/sandbox_test.exs" => """
      defmodule App.SandboxTest do
        use ExUnit.Case

        test "builds" do
          assert %ExSandbox.Sandbox{id: "a"} = build()
        end
      end
      """
    })

    assert [%Gatehouse.Finding{file: "test/app/sandbox_test.exs", line: 5, blocking: true}] =
             Check.findings(root, @declared)
  end

  @tag scenario: "testing/FR-1030/S1"
  test "a mechanism defined in a product test is refused", %{tmp_dir: root} do
    product(root, %{
      "test/support/fake_mechanism.ex" => """
      defmodule App.FakeMechanism do
        @behaviour ExSandbox.Mechanism
      end
      """
    })

    assert [%Gatehouse.Finding{file: "test/support/fake_mechanism.ex", line: 2}] =
             Check.findings(root, @declared)
  end

  @tag scenario: "platform/FR-132/S3"
  test "a module named in config as a key or a value is refused", %{tmp_dir: root} do
    product(root, %{
      "config/test.exs" => """
      import Config

      config :lagrange_hosting, sandbox_mechanisms: %{elixir: ExSandbox.Mechanism.Beam}
      config :ash_sandbox, AshSandbox.EncryptedSecret, key: "test-key"
      """
    })

    assert [
             %{file: "config/test.exs", line: 3, module: "ExSandbox.Mechanism.Beam"},
             %{file: "config/test.exs", line: 4, module: "AshSandbox.EncryptedSecret"}
           ] = Encapsulated.references(root, @declared)
  end

  @tag scenario: "platform/FR-132/S4"
  test "a product whose packages declare nothing passes whatever it names", %{tmp_dir: root} do
    product(root, %{
      "lib/app/environments.ex" => """
      defmodule App.Environments do
        def runtime?, do: ExSandbox.Mechanism.Docker.runtime_available?()
      end
      """
    })

    assert Encapsulated.references(root, %{}) == []
    assert Check.findings(root, %{}) == []
  end

  @tag scenario: "platform/FR-132/S5"
  test "prose naming the module passes", %{tmp_dir: root} do
    product(root, %{
      "lib/app/environments.ex" => """
      defmodule App.Environments do
        @moduledoc "Reaches the sandbox through the platform, never ExSandbox.Mechanism."

        # ExSandbox.Egress.Allowlist.parse/2 answered this before the platform did.
        def refusal, do: "the network allowlist refused, see AshSandbox.EncryptedSecret"
      end
      """
    })

    assert Encapsulated.references(root, @declared) == []
  end
end
