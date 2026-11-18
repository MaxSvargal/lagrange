defmodule Lagrange.Hosting.Beam.RefitTest do
  @moduledoc """
  A placement follows its environment's readings both ways (`sandbox/FR-288`).
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.SandboxSample

  @mib 1024 * 1024

  defp gateway(total_mb, reserved_mb) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: "gw-#{System.unique_integer([:positive])}",
        max_sandboxes: 10,
        memory_total_mb: total_mb,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.Changeset.for_update(:grow, %{memory_mb: reserved_mb}, authorize?: false)
    |> Ash.update!()
  end

  defp placement(gateway, memory_mb) do
    Placement
    |> Ash.Changeset.for_create(
      :place,
      %{
        sandbox_id: Ash.UUID.generate(),
        gateway_id: gateway.id,
        cookie_ref: "peer:stdio",
        memory_mb: memory_mb
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Map.put(:gateway, gateway)
  end

  defp reading(environment_id, mb) do
    SandboxSample
    |> Ash.Changeset.for_create(
      :record,
      %{environment_id: environment_id, peak_bytes: mb * @mib},
      authorize?: false
    )
    |> Ash.create!()
  end

  defp reserved(%Placement{id: id}), do: Ash.get!(Placement, id, authorize?: false).memory_mb
  defp reserved(%Gateway{id: id}), do: Ash.get!(Gateway, id, authorize?: false).memory_reserved_mb

  test "a cold-start reservation falls to the readings, freeing the gateway for new starts" do
    environment_id = Ash.UUID.generate()
    gateway = gateway(4600, 9216)
    placement = placement(gateway, 768)
    for mb <- [100, 110, 120], do: reading(environment_id, mb)

    :ok = Placements.refit(placement, environment_id, 1536, 120)

    assert reserved(placement) == 256
    assert reserved(gateway) == 9216 - 768 + 256
  end

  test "a measured reservation above the floor is the 95th percentile with headroom" do
    environment_id = Ash.UUID.generate()
    gateway = gateway(4600, 768)
    placement = placement(gateway, 768)
    reading(environment_id, 240)

    :ok = Placements.refit(placement, environment_id, 1536, 240)

    assert reserved(placement) == 300
    assert reserved(gateway) == 300
  end

  test "a sandbox past its readings is re-reserved at its peak" do
    environment_id = Ash.UUID.generate()
    gateway = gateway(1000, 900)
    placement = placement(gateway, 300)
    reading(environment_id, 240)

    log = capture_log(fn -> :ok = Placements.refit(placement, environment_id, 1536, 450) end)

    assert reserved(placement) == 450
    assert reserved(gateway) == 1050
    assert log =~ "takes no new sandbox"
  end
end
