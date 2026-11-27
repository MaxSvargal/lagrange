defmodule Lagrange.Hosting.GatewayWireVersionsTest do
  @moduledoc """
  `hosting/FR-002/S4` and `S5`: the pinned ex_sandbox against each ref
  `ops/baselines/gateway_wire.tsv` says a host may still run, in both
  directions, with the other side's code on an OTP `:peer`. The `gateway_wire`
  tier builds each ref once and runs as a `prepush` tier lane.
  """
  use ExUnit.Case, async: false

  alias Lagrange.Hosting.GatewayWirePeer, as: Peer
  alias Lagrange.Hosting.GatewayWireRecorder, as: Recorder

  @moduletag :gateway_wire
  @moduletag timeout: 600_000

  @set [
    owner_ref: "o",
    template_ref: "t",
    cpu_limit: 250,
    extra_service_ports: [8081],
    context: %{probe: :p}
  ]

  setup do
    Recorder.reset()
    path = "/tmp/lgwv-#{System.unique_integer([:positive])}.sock"
    on_exit(fn -> File.rm(path) end)
    {:ok, path: path}
  end

  defp client_spec(path),
    do: %{
      id: :gateway_client,
      start: {ExSandbox.Mechanism.Gateway, :start_link, [[socket_path: path]]}
    }

  defp gateway_spec(path),
    do: %{
      id: :gateway,
      start:
        {ExSandbox.Gateway, :start_link,
         [[socket_path: path, mechanism: Recorder, name: :wire_gateway]]},
      type: :supervisor
    }

  for ref <- Peer.refs() do
    @ref ref

    @tag scenario: "hosting/FR-002/S4"
    @tag quarantine: {"orchestrator", ~D[2026-11-28]}
    test "S4: the client of #{String.slice(ref, 0, 8)} against the pinned gateway", %{path: path} do
      start_supervised!(
        {ExSandbox.Gateway, socket_path: path, mechanism: Recorder, name: :wire_gateway}
      )

      peer = Peer.start(@ref)
      Peer.start_child(peer, client_spec(path))

      old = :peer.call(peer, Kernel, :struct, [ExSandbox.Sandbox, [id: "s4"] ++ @set])
      set = if Map.has_key?(old, :listed), do: [listed: false], else: []
      old = :peer.call(peer, Kernel, :struct, [old, set])
      expected = struct(ExSandbox.Sandbox, [id: "s4"] ++ @set ++ set)
      call = &:peer.call(peer, ExSandbox.Mechanism.Gateway, &1, &2, 30_000)

      assert {:ok, %{id: "s4", mechanism_ref: "rec-s4"}} = call.(:provision, [old])
      assert call.(:status, [old]) == {:ok, :running}
      assert call.(:list_running, []) == {:ok, ["rec-a"]}
      assert call.(:destroy, [old]) == :ok

      assert Recorder.received() ==
               [provision: expected, status: expected, destroy: expected]
    end

    @tag scenario: "hosting/FR-002/S5"
    test "S5: the pinned client against the gateway of #{String.slice(ref, 0, 8)}", %{path: path} do
      peer = Peer.start(@ref)
      Peer.start_child(peer, gateway_spec(path))
      assert File.exists?(path), "the gateway listens once its supervisor has started"
      start_supervised!({ExSandbox.Mechanism.Gateway, socket_path: path})

      sandbox = struct(ExSandbox.Sandbox, [id: "s5"] ++ @set)

      case ExSandbox.Mechanism.Gateway.provision(sandbox) do
        {:error, {:gateway_version, %{client: 3, gateway: versions}}} ->
          refute 3 in versions
          assert {:error, {:gateway_version, _}} = ExSandbox.Mechanism.Gateway.status(sandbox)

        provisioned ->
          assert {:ok, %ExSandbox.Sandbox{id: "s5", mechanism_ref: "rec-s5"}} = provisioned
          assert ExSandbox.Mechanism.Gateway.status(sandbox) == {:ok, :running}
          assert ExSandbox.Mechanism.Gateway.list_running() == {:ok, ["rec-a"]}
          assert ExSandbox.Mechanism.Gateway.destroy(sandbox) == :ok

          assert [provision: _, status: _, destroy: _] =
                   :peer.call(peer, Recorder, :received, [])
      end
    end
  end
end
