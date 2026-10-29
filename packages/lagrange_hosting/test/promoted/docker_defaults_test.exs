defmodule Lagrange.Hosting.Promoted.DockerDefaultsTest do
  @moduledoc """
  A Docker-backed stack publishes the application port and runs the fullstack
  image without per-stack configuration (`sandbox/FR-109/S1`--`S3`, `S6`,
  `S7`), graded on what the provisioning saga records and hands the mechanism.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  alias Lagrange.Hosting.FullstackImage
  alias Lagrange.Hosting.Provision

  @moduletag capture_log: true

  setup do
    with_config(:lagrange_hosting, sandbox_service_ports: %{})
    with_config(:lagrange_hosting, sandbox_images: %{})
    :ok
  end

  defp environment(stack), do: %{target_stack: stack, template_name: Atom.to_string(stack)}

  describe "an unconfigured Docker stack" do
    @describetag scenario: "sandbox/FR-109/S1"

    test "publishes the application port and runs the digest-tagged fullstack image" do
      with_config(:lagrange_hosting, sandbox_mechanisms: %{docker: ExSandbox.Mechanism.Docker})
      assert Provision.service_port(environment(:docker)) == FullstackImage.service_port()
      assert Provision.template_ref(environment(:docker)) == FullstackImage.image()
      assert FullstackImage.image() =~ ~r/:[0-9a-f]{12}\z/
    end
  end

  describe "a configured entry" do
    @describetag scenario: "sandbox/FR-109/S2"

    test "wins over the default and an environment's own image, including a port named as none" do
      with_config(:lagrange_hosting,
        sandbox_mechanisms: %{
          docker: ExSandbox.Mechanism.Docker,
          closed: ExSandbox.Mechanism.Docker
        }
      )

      with_config(:lagrange_hosting, sandbox_service_ports: %{docker: 8080, closed: nil})
      with_config(:lagrange_hosting, sandbox_images: %{docker: "my-image:1"})

      assert Provision.service_port(environment(:docker)) == 8080
      assert Provision.template_ref(environment(:docker)) == "my-image:1"
      assert Provision.service_port(environment(:closed)) == nil

      own = %{target_stack: :docker, template_name: "alpine:3"}
      assert Provision.template_ref(own) == "my-image:1"
    end
  end

  describe "with no entry" do
    @describetag scenario: "sandbox/FR-109/S7"

    test "an environment's own image is kept" do
      with_config(:lagrange_hosting, sandbox_mechanisms: %{docker: ExSandbox.Mechanism.Docker})
      own = %{target_stack: :docker, template_name: "alpine:3"}
      assert Provision.template_ref(own) == "alpine:3"
    end
  end

  describe "a stack backed by another mechanism" do
    @describetag scenario: "sandbox/FR-109/S3"

    test "publishes nothing and keeps its template name" do
      with_config(:lagrange_hosting, sandbox_mechanisms: %{elixir: __MODULE__.Unaddressable})
      assert Provision.service_port(environment(:elixir)) == nil
      assert Provision.template_ref(environment(:elixir)) == "elixir"
    end
  end

  describe "an unconfigured beam stack" do
    @describetag scenario: "sandbox/FR-109/S6"

    test "publishes the application port and keeps its template name" do
      with_config(:lagrange_hosting, sandbox_mechanisms: %{elixir: ExSandbox.Mechanism.Beam})
      assert Provision.service_port(environment(:elixir)) == FullstackImage.service_port()
      assert Provision.template_ref(environment(:elixir)) == "elixir"
    end
  end
end
