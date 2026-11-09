defmodule Lagrange.Hosting.Workers.DeploymentSnapshotGateTest do
  @moduledoc """
  `sandbox/FR-231`: a publish whose pre-migration snapshot does not complete
  applies no migration.

  Driven through `Lagrange.Hosting.Workers.DeploymentWorker.migrate/1`, the phase itself,
  with a run whose store refuses the credential. The run carries no
  `target_workspace`: the first thing past the gate (`withhold/1`) reads it, so
  a gate that let the phase continue raises a `KeyError` here instead of
  passing.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Hosting.Credentials.Credential
  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.StoreSnapshot
  alias Lagrange.Hosting.StoreSnapshots
  alias Lagrange.Hosting.Workers.DeploymentWorker

  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  setup %{tmp_dir: root} do
    with_config(:lagrange_hosting, [{StoreSnapshot, root: root}])

    sandbox_id = Ecto.UUID.generate()
    {:ok, store} = DataStore.create(sandbox_id)

    on_exit(fn ->
      DataStore.destroy(sandbox_id)
    end)

    %{sandbox_id: sandbox_id, store: store}
  end

  @tag subject:
         "Lagrange.Hosting.Workers.DeploymentWorker/snapshot-does-complete-stops-phase-before-any"
  test "a snapshot that does not complete stops the phase before any migration", ctx do
    environment_id = Ecto.UUID.generate()
    deployment_id = Ecto.UUID.generate()

    run = %{
      world: %{target: %{id: environment_id}},
      record: %{id: ctx.sandbox_id},
      deployment: %{id: deployment_id},
      credential: %Credential{
        host: "localhost",
        host_from_sandbox: "localhost",
        port: 5432,
        database: ctx.store.data_store_ref,
        role: ctx.store.role,
        secret: "not-the-secret"
      }
    }

    assert {:error, {:migrate, message}} = DeploymentWorker.migrate(run)
    assert message =~ "no migration was applied"
    assert message =~ "pre-migration snapshot"

    assert {:ok, [row]} = StoreSnapshots.list(environment_id)
    assert row.state == :failed
    assert row.reason == :pre_migrate
    assert row.deployment_ref == deployment_id
    assert message =~ row.id
  end
end
