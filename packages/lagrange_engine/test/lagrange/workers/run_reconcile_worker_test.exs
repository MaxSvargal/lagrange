defmodule Lagrange.Engine.Workers.RunReconcileWorkerTest do
  @moduledoc """
  The inactive-tenant sweep decides in its query: exactly the
  live runs whose tenant
  is not an active one are cancelled, whatever state the tenant is in, and
  whether or not its row still exists.

  A tenant yields a scope only while active, so every run is started under
  an active tenant of its own and then moved into its generated place: the
  tenant is suspended or offboarded, or the run is pointed at a tenant still
  provisioning, or at a tenant id no row has.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: unstated -- the sweep cancels exactly the live runs of tenants that are not active
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Workers.RunReconcileWorker
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Engine.Test.Generators

  import Ecto.Query, only: [from: 2]

  @places [:active, :suspended, :offboarding, :provisioning, :missing]

  @tag subject:
         "Lagrange.Engine.Workers.RunReconcileWorker/cancels-exactly-live-runs-tenants-active"
  property "cancels exactly the live runs of tenants that are not active" do
    check all(
            places <- list_of(member_of(@places), min_length: 1, max_length: 5),
            started <- list_of(boolean(), length: length(places)),
            max_runs: 8
          ) do
      runs = places |> Enum.zip(started) |> Enum.map(fn {place, s} -> {place, run(place, s)} end)

      assert :ok = RunReconcileWorker.perform(%Oban.Job{args: %{}})

      for {place, run} <- runs do
        ended = Ash.get!(Run, run.id, authorize?: false)

        if place == :active do
          assert ended.state == run.state, "a run of an active tenant was ended"
        else
          assert {ended.state, ended.terminal_cause} == {:cancelled, :cancelled_tenant_inactive},
                 "a run of a #{place} tenant was left #{ended.state}"
        end
      end
    end
  end

  defp run(place, started?) do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "reconcile-#{uid()}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t-#{uid()}"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :shout,
          instruction: "a settings screen",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    run =
      if started?,
        do: Engine.start_run!(run, %{current_stage: :shout}, scope: scope),
        else: run

    place(place, tenant, run)
    run
  end

  defp place(:active, _tenant, _run), do: :ok

  defp place(:suspended, tenant, _run) do
    {:ok, _} = Lagrange.Tenancy.suspend_tenant(tenant, "unpaid", actor: admin())
  end

  defp place(:offboarding, tenant, _run) do
    {:ok, _} = Lagrange.Tenancy.offboard_tenant(tenant, actor: admin())
  end

  defp place(:provisioning, _tenant, run),
    do: repoint(run, Generators.Tenancy.generate(Generators.Tenancy.tenant()).id)

  defp place(:missing, _tenant, run), do: repoint(run, Ash.UUID.generate())

  # In SQL: no action moves a run to another tenant, and that is the point.
  defp repoint(run, tenant_id) do
    Repo.update_all(
      from(r in "engine_runs", where: r.id == type(^run.id, :binary_id)),
      set: [tenant_id: Ecto.UUID.dump!(tenant_id)]
    )
  end

  defp admin, do: Generators.Accounts.platform_admin()

  defp uid, do: System.unique_integer([:positive])
end
