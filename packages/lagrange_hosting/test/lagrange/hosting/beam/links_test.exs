defmodule Lagrange.Hosting.Beam.LinksTest do
  @moduledoc """
  A sandbox placed on a remote gateway is routed to that gateway's client, and
  its address names the gateway's link address in place of loopback.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.WorkspaceHome
  alias Lagrange.Hosting.Beam.WorkspaceHomes
  alias Lagrange.Storage.Backend.Service, as: WorkspaceService

  defp available(attrs) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      Map.merge(
        %{
          node_name: "gw-#{System.unique_integer([:positive])}",
          max_sandboxes: 10,
          memory_total_mb: 4096,
          hardening_available: true
        },
        attrs
      ),
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!()
  end

  defp placed(mechanism) do
    id = Ash.UUID.generate()
    sandbox = %ExSandbox.Sandbox{id: id, owner_ref: "o", template_ref: "t", memory_limit_mb: 256}
    {:ok, _sandbox} = Placements.place(mechanism, sandbox)
    id
  end

  setup do
    remote = available(%{launch_target: "acme-gw@10.77.0.2"})

    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [ExSandbox.Mechanism.Gateway, ExSandbox.Mechanism.Beam], pressure_limit: nil},
      {Links, routing: true, ready: [remote.id]}
    ])

    {:ok, remote: remote, local: available(%{memory_total_mb: 1024})}
  end

  @tag scenario: "sandbox/FR-338/S1"
  test "a remote sandbox's loopback address names its gateway's link address", ctx do
    id = placed(ExSandbox.Mechanism.Gateway)

    assert Links.route(id) == {:via, Registry, {Links.Registry, {:client, ctx.remote.id}}}
    assert Links.address(id, {:ok, "127.0.0.1:41000"}) == {:ok, "10.77.0.2:41000"}
    assert Links.remote?(id)
  end

  @tag scenario: "sandbox/FR-338/S1"
  test "a local sandbox keeps its address and the default client" do
    id = placed(ExSandbox.Mechanism.Beam)

    assert Links.route(id) == nil
    refute Links.remote?(id)
    assert Links.address(id, {:ok, "127.0.0.1:41000"}) == {:ok, "127.0.0.1:41000"}
    assert Links.address(id, {:error, :not_found}) == {:error, :not_found}
  end

  defmodule RefusingProbe do
    def run(_client, gateway_id) do
      send(:links_test, {:probed, gateway_id})
      {:error, {:copy, {:error, :einval}}}
    end
  end

  @tag scenario: "sandbox/FR-345/S2"
  test "a gateway whose workspace probe fails is taken out of service", ctx do
    Process.register(self(), :links_test)
    with_config(:lagrange_hosting, [{Links, routing: true, workspace_probe: RefusingProbe}])

    log = ExUnit.CaptureLog.capture_log(fn -> assert Links.hello(%{}, ctx.remote) == :ok end)

    assert_received {:probed, id} when id == ctx.remote.id
    assert log =~ "failed its workspace probe"
    gateway = Ash.get!(Gateway, ctx.remote.id, authorize?: false)
    assert {gateway.status, gateway.unavailable_reason} == {:unavailable, :probe_failed}
    refute ctx.remote.id in Links.ready_ids()
  end

  defmodule SocketAt do
    def socket(path), do: {:ok, path}
  end

  defp short_socket do
    socket = Path.join(System.tmp_dir!(), "lgl-#{System.unique_integer([:positive])}.sock")
    on_exit(fn -> File.rm(socket) end)
    socket
  end

  defp homed_on(gateway) do
    key = "tenant-#{System.unique_integer([:positive])}/workspaces/#{Ash.UUID.generate()}"

    Ash.create!(WorkspaceHome, %{workspace: key, gateway_id: gateway.id},
      action: :claim,
      authorize?: false
    )

    key
  end

  describe "a workspace homed on a remote gateway" do
    test "resolves to this host while the gateway's workspace service has not answered", ctx do
      key = homed_on(ctx.remote)
      with_config(:lagrange_hosting, [{Links, routing: true, workspace_services: []}])

      assert WorkspaceHomes.home(key) == nil
    end

    @tag scenario: "sandbox/FR-1558/S1"
    test "resolves to the gateway once its workspace service answered", ctx do
      key = homed_on(ctx.remote)

      with_config(:lagrange_hosting, [
        {Links, routing: true, workspace_services: [ctx.remote.id]}
      ])

      assert WorkspaceHomes.home(key) == {:gateway, WorkspaceHomes, ctx.remote.id}
    end
  end

  describe "a gateway's workspace service" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "is served when it answers a request", ctx do
      socket = short_socket()
      start_supervised!({WorkspaceService, socket: socket, tenants_root: ctx.tmp_dir})

      assert WorkspaceHomes.served?(SocketAt, socket)
    end

    test "is not served when its link closes as the launcher refuses the target" do
      socket = short_socket()
      {:ok, listen} = :gen_tcp.listen(0, [:binary, ifaddr: {:local, socket}, active: false])

      start_supervised!(
        {Task,
         fn ->
           {:ok, conn} = :gen_tcp.accept(listen)
           :gen_tcp.close(conn)
         end}
      )

      refute WorkspaceHomes.served?(SocketAt, socket)
    end

    test "is not served when the gateway has no workspace link", ctx do
      refute WorkspaceHomes.served?(ctx.remote.id)
    end
  end
end
