defmodule Lagrange.Hosting.Beam.BrowserReservationTest do
  @moduledoc "A sandbox with no environment reserves what it uses (`sandbox/FR-322`)."
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.SandboxSample
  alias Lagrange.Hosting.SandboxRecord

  require Ash.Query

  @mib 1024 * 1024

  defmodule PlacedMechanism do
  end

  setup do
    with_config(:lagrange_hosting, [
      {Placements, mechanisms: [PlacedMechanism], admission_wait_ms: 0, launch_limit: nil}
    ])

    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: "gw-#{System.unique_integer([:positive])}",
        max_sandboxes: 100,
        memory_total_mb: 1_000_000,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!()

    :ok
  end

  defp reading(key, mb) do
    SandboxSample
    |> Ash.Changeset.for_create(:record, %{environment_id: key, peak_bytes: mb * @mib},
      authorize?: false
    )
    |> Ash.create!()
  end

  defp browser(template, cap_mb) do
    %ExSandbox.Sandbox{
      id: Ash.UUID.generate(),
      owner_ref: "browser",
      template_ref: template,
      memory_limit_mb: cap_mb
    }
  end

  defp reserved(sandbox_id) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^sandbox_id and active == true)
    |> Ash.read_one!(authorize?: false)
    |> Map.fetch!(:memory_mb)
  end

  defp admitted_mb(sandbox) do
    {:ok, holder} = Placements.admit(PlacedMechanism, sandbox)
    mb = reserved(sandbox.id)
    :ok = Placements.discharge(holder)
    mb
  end

  defp application_mb(environment_id, cap_mb) do
    record =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: environment_id,
          template_ref: "app",
          memory_limit_mb: cap_mb,
          mechanism: :elixir
        },
        authorize?: false
      )
      |> Ash.create!()

    {:ok, _placed} =
      Placements.place(PlacedMechanism, %ExSandbox.Sandbox{
        id: record.id,
        owner_ref: record.owner_ref,
        template_ref: "app",
        memory_limit_mb: cap_mb
      })

    reserved(record.id)
  end

  defp template, do: "browser-#{System.unique_integer([:positive])}"

  @tag scenario: "sandbox/FR-322/S1"
  test "a browser with readings reserves its p95" do
    template = template()
    for _ <- 1..20, do: reading(Placements.template_key(template), 600)

    assert admitted_mb(browser(template, 3072)) == 750
  end

  @tag scenario: "sandbox/FR-322/S2"
  test "a browser without readings reserves its cap" do
    assert admitted_mb(browser(template(), 3072)) == 3072
  end

  @tag subject: "Lagrange.Hosting.Beam.Placements#template_key"
  property "a browser's reservation equals a same-sized application's" do
    check all(readings <- list_of(integer(1..4000), min_length: 1, max_length: 12), max_runs: 15) do
      template = template()
      environment_id = Ash.UUID.generate()

      for mb <- readings do
        reading(Placements.template_key(template), mb)
        reading(environment_id, mb)
      end

      assert admitted_mb(browser(template, 3072)) == application_mb(environment_id, 3072)
    end
  end
end
