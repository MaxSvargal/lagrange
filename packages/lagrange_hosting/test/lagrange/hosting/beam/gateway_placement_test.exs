defmodule Lagrange.Hosting.Beam.GatewayPlacementTest do
  @moduledoc """
  A sandbox started through the gateway client runs in the same slice as one
  started in process, so it is placed the same way. It
  outlives a platform restart, so its placement does too,
  and one that runs with no placement is placed at boot.
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]
  # protects: a sandbox started through the gateway client is placed

  require Ash.Query

  alias ExSandbox.Mechanism.Gateway, as: GatewayClient
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.SandboxRecord

  @stack :gateway_placement

  setup do
    # No `mechanisms:`: the default set is the subject.
    with_config(:lagrange_hosting, [
      {Placements,
       pressure_limit: nil, launch_limit: nil, local_memory_mb: 4096, admission_wait_ms: 0}
    ])

    with_config(:lagrange_hosting, sandbox_mechanisms: %{@stack => :gateway})
    :ok
  end

  defp record(state) do
    provisioned =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: Ash.UUID.generate(),
          template_ref: "gateway-placement",
          mechanism: @stack,
          memory_limit_mb: 512
        },
        authorize?: false
      )
      |> Ash.create!()
      |> Ash.update!(%{}, action: :mark_starting, authorize?: false)

    case state do
      :starting ->
        provisioned

      :running ->
        Ash.update!(provisioned, %{address: "127.0.0.1:1"},
          action: :mark_running,
          authorize?: false
        )
    end
  end

  defp sandbox(record) do
    %ExSandbox.Sandbox{
      id: record.id,
      owner_ref: record.owner_ref,
      template_ref: "gateway-placement",
      memory_limit_mb: 512
    }
  end

  defp placement(record) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^record.id and active == true)
    |> Ash.read_one!(authorize?: false)
  end

  defp local_gateway do
    Gateway
    |> Ash.Query.filter(is_nil(launch_target))
    |> Ash.read_one!(authorize?: false)
  end

  defp boot, do: capture_log(fn -> :ok = Placements.register_local() end)

  test "a start through the gateway client reserves room and records a placement" do
    assert Placements.placed?(GatewayClient)
    boot()
    started = record(:starting)

    assert {:ok, %ExSandbox.Sandbox{}} = Placements.place(GatewayClient, sandbox(started))
    assert %Placement{memory_mb: 512} = placement(started)
    assert local_gateway().memory_reserved_mb == 512
  end

  test "a restart keeps the placements of gateway sandboxes and places the unplaced ones" do
    boot()
    placed = record(:starting)
    {:ok, _} = Placements.place(GatewayClient, sandbox(placed))

    placed =
      Ash.update!(placed, %{address: "127.0.0.1:1"}, action: :mark_running, authorize?: false)

    unplaced = record(:running)
    waiting = record(:starting)
    %Placement{id: kept} = placement(placed)

    boot()

    assert %Placement{id: ^kept} = placement(placed),
           "a sandbox that outlived the restart keeps its placement"

    assert %Placement{memory_mb: 512} = placement(unplaced)
    assert placement(waiting) == nil
    assert local_gateway().memory_reserved_mb == 1024

    boot()
    assert local_gateway().memory_reserved_mb == 1024
  end

  test "a boot leaves a drained local gateway draining and logs no refusal" do
    boot()

    local_gateway()
    |> Ash.Changeset.for_update(:drain, %{}, authorize?: false)
    |> Ash.update!()

    log = capture_log(fn -> :ok = Placements.register_local() end)

    assert local_gateway().status == :draining
    refute log =~ "not admitted"
  end
end
