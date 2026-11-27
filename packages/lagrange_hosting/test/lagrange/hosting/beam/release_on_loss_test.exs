defmodule Lagrange.Hosting.Beam.ReleaseOnLossTest do
  @moduledoc """
  A lost gateway's sandboxes are released and queued for a restart together,
  or neither happens (`sandbox/FR-281`).
  """
  # Sync: db_ddl -- the failing case adds a constraint to `oban_jobs`, which locks the table.
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  require Ash.Query

  alias Lagrange.Hosting.Beam.{Gateway, Placement}
  alias Lagrange.Hosting.Workers.RestartSandbox
  alias Lagrange.Platform.TestRepo

  setup do
    gateway =
      Ash.Seed.seed!(Gateway, %{
        node_name: "gw-#{System.unique_integer([:positive])}@host",
        max_sandboxes: 10,
        memory_total_mb: 8192,
        memory_reserved_mb: 1024,
        hardening_available: true,
        status: :available
      })

    ids = for n <- 1..2, do: "sandbox-#{n}-#{System.unique_integer([:positive])}"

    for id <- ids do
      Ash.Seed.seed!(Placement, %{
        sandbox_id: id,
        cookie_ref: "cookie",
        gateway_id: gateway.id,
        memory_mb: 512,
        active: true
      })
    end

    %{gateway: gateway, ids: ids}
  end

  defp lose(gateway) do
    gateway
    |> Ash.Changeset.for_update(:mark_unavailable, %{}, authorize?: false)
    |> Ash.update(authorize?: false)
  end

  defp active(gateway) do
    Placement
    |> Ash.Query.filter(gateway_id == ^gateway.id and active == true)
    |> Ash.read!(authorize?: false)
  end

  defp queued, do: Enum.map(all_enqueued(worker: RestartSandbox), & &1.args["sandbox_id"])

  test "a lost gateway's placements are released and each sandbox queued for a restart", %{
    gateway: gateway,
    ids: ids
  } do
    assert {:ok, %{status: :unavailable}} = lose(gateway)
    assert active(gateway) == []
    assert Enum.sort(queued()) == Enum.sort(ids)
  end

  test "a restart that cannot be queued leaves the gateway and its placements as they were", %{
    gateway: gateway,
    ids: [_first, second]
  } do
    TestRepo.query!(
      "ALTER TABLE oban_jobs ADD CONSTRAINT release_on_loss_test CHECK (args->>'sandbox_id' IS DISTINCT FROM '#{second}')"
    )

    assert {:error, _error} = lose(gateway)
    assert Ash.get!(Gateway, gateway.id, authorize?: false).status == :available
    assert length(active(gateway)) == 2
    assert queued() == []
  end
end
