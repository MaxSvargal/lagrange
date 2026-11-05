defmodule Lagrange.Hosting.ProductQuestionsTest do
  @moduledoc "The platform answers what a product asked a sandbox library (`platform/FR-133`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Registry

  defmodule Dead do
    @moduledoc false
    def runtime_available?, do: false
  end

  defmodule Alive do
    @moduledoc false
    def runtime_available?, do: true
  end

  @tag scenario: "platform/FR-133/S1"
  test "the configured container runtime's answer is the platform's" do
    with_config(:lagrange_hosting, container_runtime: Dead)
    refute Hosting.container_runtime_available?()

    with_config(:lagrange_hosting, container_runtime: Alive)
    assert Hosting.container_runtime_available?()
  end

  @tag scenario: "platform/FR-133/S2"
  test "a refused allowlist is one sentence naming the entries, any other failure is nothing" do
    assert {:error, refusal} = Hosting.Egress.parse(["127.0.0.1", "nonsense entry"])

    message = Hosting.allowlist_refusal_message({:error, {:network_allowlist_refused, refusal}})
    assert message =~ "network allowlist"
    assert message =~ "nonsense entry"

    assert Hosting.allowlist_refusal_message({:error, :mechanism_error}) == nil
  end

  @tag scenario: "platform/FR-133/S3"
  test "beam runs on the gateway once a socket is configured, docker is the container mechanism" do
    with_config(:lagrange_hosting, sandbox_mechanisms: %{elixir: :beam, docker: :docker})

    with_config(:ex_sandbox, gateway_client: [])
    assert Registry.fetch!(:elixir) == ExSandbox.Mechanism.Beam
    assert Registry.fetch!(:docker) == ExSandbox.Mechanism.Docker

    with_config(:ex_sandbox, gateway_client: [socket_path: "/run/ex-sandbox/gateway.sock"])
    assert Registry.fetch!(:elixir) == ExSandbox.Mechanism.Gateway
    assert Registry.resolve(:gateway) == ExSandbox.Mechanism.Gateway
    assert Registry.resolve(Lagrange.Hosting.Test.Mechanism) == Lagrange.Hosting.Test.Mechanism
  end

  @tag scenario: "platform/FR-133/S5"
  test "the rehearsal placeholder decrypts under the current key to no credential" do
    placeholder = Hosting.rehearsal_placeholder()

    assert {:ok, "rehearsal-placeholder"} =
             AshSandbox.EncryptedSecret.cast_stored(placeholder, [])

    refute placeholder =~ "rehearsal"
  end

  test "the package declares the libraries it encapsulates" do
    declared = Application.get_env(:lagrange_hosting, :lagrange_encapsulates)

    assert Enum.map(declared, &(&1 |> Macro.underscore() |> String.to_atom())) ==
             [:ex_sandbox, :ash_sandbox]

    assert Enum.all?(declared, &Code.ensure_loaded?/1)
  end
end
