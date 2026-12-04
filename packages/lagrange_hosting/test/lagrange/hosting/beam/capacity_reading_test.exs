defmodule Lagrange.Hosting.Beam.CapacityReadingTest do
  @moduledoc """
  The capacity reading names each gateway's amounts and the starts waiting
  for room (`deployment/FR-429`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Workers.AwaitCapacity

  defp gateway(name, total_mb, reserved_mb) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: name,
        max_sandboxes: 10,
        memory_total_mb: total_mb,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.Changeset.for_update(:grow, %{memory_mb: reserved_mb}, authorize?: false)
    |> Ash.update!()
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!()
  end

  test "two gateways and one waiting start" do
    gateway("gw-a-#{System.unique_integer([:positive])}", 4600, 9216)
    gateway("gw-b-#{System.unique_integer([:positive])}", 2000, 500)
    {:ok, _job} = AwaitCapacity.await(Ash.UUID.generate())

    reading = Placements.capacity()

    assert [
             %{status: :available, memory_total_mb: 4600, memory_reserved_mb: 9216},
             %{status: :available, memory_total_mb: 2000, memory_reserved_mb: 500}
           ] = reading.gateways

    assert reading.waiting == 1
    assert is_integer(reading.oldest_wait_s)
    assert reading.hold_s == div(Placements.admission_wait_ms(), 1000)

    lines = String.split(Placements.capacity_lines(), "\n")
    assert Enum.any?(lines, &(&1 =~ ~r/^gateway\tgw-a-\d+\tavailable\t4600\t9216$/))
    assert List.last(lines) =~ ~r/^waiting\t1\t\d+\t\d+$/
  end

  test "no wait reads as a dash" do
    assert Placements.capacity().waiting == 0

    assert Placements.capacity_lines() |> String.split("\n") |> List.last() =~
             ~r/^waiting\t0\t-\t/
  end
end
