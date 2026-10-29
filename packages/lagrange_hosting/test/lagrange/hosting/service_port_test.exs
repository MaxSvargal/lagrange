defmodule Lagrange.Hosting.ServicePortTest do
  @moduledoc """
  Where the port an application listens on inside a sandbox comes from.

  ## Why the port is the thing under test and the address is not

  The address is the host's half of the mapping and the mechanism assigns it:
  `Lagrange.Hosting.Lifecycle` writes back whatever `start/1` returned, and
  `Axonn.Routing.RouteSourceTest` covers what is done with it afterwards. The
  *container's* half is the platform's, and it is the half a request could
  plausibly try to name -- "preview my app on 3000" is a sentence a client
  could send. So this asserts there is no path by which it arrives.

  `Axonn.Studio.PreviewMechanismTest` is the same claim for the mechanism, made
  against the arity of the read; this one is made against the write.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  # `Lagrange.Hosting.DataStore` issues `CREATE DATABASE` outside the sandbox
  # transaction, so everything the saga writes commits -- the same reason
  # `Axonn.Hosting.ProvisionTest` carries both tags.
  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  alias Lagrange.Hosting.Provision

  defmodule RecordingMechanism do
    @moduledoc false
    @behaviour ExSandbox.Mechanism

    def start_link, do: Agent.start_link(fn -> nil end, name: __MODULE__)

    @doc "The `ExSandbox.Sandbox` the platform actually handed the mechanism."
    def last_sandbox, do: Agent.get(__MODULE__, & &1)

    @impl true
    def required_capabilities, do: []

    @impl true
    def provision(sandbox) do
      Agent.update(__MODULE__, fn _ -> sandbox end)
      {:ok, %{sandbox | mechanism_ref: "mech-" <> sandbox.id}}
    end

    @impl true
    def start(sandbox), do: {:ok, sandbox}
    @impl true
    def stop(sandbox), do: {:ok, sandbox}
    @impl true
    def destroy(_sandbox), do: :ok
    @impl true
    def status(_sandbox), do: {:ok, :provisioned}
    @impl true
    def list_running, do: {:ok, []}
    @impl true
    def usage(_sandbox), do: {:ok, %{}}

    @impl true
    def execute(_sandbox, {_cmd, _args}, _opts \\ []),
      do: {:error, {:could_not_run, :not_supported}}
  end

  setup do
    with_config(:lagrange_hosting, sandbox_mechanisms: %{recording: RecordingMechanism})
    start_supervised!(%{id: RecordingMechanism, start: {RecordingMechanism, :start_link, []}})
    :ok
  end

  defp configure_ports(ports), do: with_config(:lagrange_hosting, sandbox_service_ports: ports)

  defp environment(overrides \\ %{}) do
    Map.merge(
      %{
        id: Ash.UUID.generate(),
        project_id: Ash.UUID.generate(),
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        target_stack: :recording,
        template_name: "conformance-template",
        cpu_limit: 500,
        memory_limit_mb: 128,
        disk_quota_mb: 256
      },
      overrides
    )
  end

  describe "the port is the deployment's, keyed by stack" do
    @tag subject: "Lagrange.Hosting.Provision/configured-stack-records-port-hands-same-value"
    test "a configured stack records its port and hands the same value to the mechanism" do
      configure_ports(%{recording: 4321})

      assert {:ok, record} = Provision.run(environment())

      assert record.service_port == 4321
      assert RecordingMechanism.last_sandbox().service_port == 4321
    end

    @tag subject: "Lagrange.Hosting.Provision/stack-entry-names-port-all"
    test "a stack with no entry names no port at all" do
      configure_ports(%{other_stack: 4321})

      assert {:ok, record} = Provision.run(environment())

      # Nil rather than a default. A published port means a bridge network,
      # which means outbound access -- a deployment that configured
      # nothing must keep the posture it had, not acquire one by omission.
      assert record.service_port == nil
      assert RecordingMechanism.last_sandbox().service_port == nil
    end
  end

  describe "nothing a caller carries is honoured" do
    @tag subject: "Lagrange.Hosting.Provision/service-port-travelling-environment-ignored"
    test "a service_port travelling on the environment is ignored" do
      configure_ports(%{recording: 4321})

      assert {:ok, record} = Provision.run(environment(%{service_port: 9999}))

      assert record.service_port == 4321,
             """
             A port supplied alongside the environment reached the sandbox.

             `Lagrange.Hosting.Provision.service_port/1` reads the environment for
             its stack and for nothing else, which is what makes this
             unreachable rather than merely unused. A future edit that reads the
             field "if present" fails here.
             """

      assert RecordingMechanism.last_sandbox().service_port == 4321
    end

    @tag subject:
           "Lagrange.Hosting.Provision/unconfigured-stack-rescued-port-travelling-environment"
    test "an unconfigured stack is not rescued by a port travelling on the environment" do
      configure_ports(%{})

      assert {:ok, record} = Provision.run(environment(%{service_port: 9999}))

      # The half that matters: with nothing configured there is no correct
      # value to compare against, so a supplied one would look like the answer.
      assert record.service_port == nil
    end

    @tag subject: "Lagrange.Hosting.Provision/address-travelling-environment-recorded"
    test "an address travelling on the environment is not recorded" do
      configure_ports(%{recording: 4321})

      assert {:ok, record} = Provision.run(environment(%{address: "10.0.0.5:80"}))

      # The address is written by `mark_running` from what `start/1` returned,
      # and by nothing else -- a provisioned sandbox has no address because
      # nothing has started yet, whatever arrived with the request.
      assert record.address == nil
    end
  end

  describe "the lookup itself" do
    @tag subject: "Lagrange.Hosting.Provision/service-port-1-reads-stack-only-stack"
    test "service_port/1 reads the stack and only the stack" do
      configure_ports(%{recording: 4321})

      assert Provision.service_port(%{target_stack: :recording}) == 4321
      assert Provision.service_port(%{target_stack: :recording, service_port: 9999}) == 4321
      assert Provision.service_port(%{target_stack: :unconfigured}) == nil
      assert Provision.service_port(%{service_port: 9999}) == nil
    end
  end
end
