defmodule Lagrange.Engine.ConvergeSlotsTest do
  @moduledoc """
  The reconciler's slot pass in one statement: after one pass,
  every tenant's
  `active_runs` is the number of its own runs holding a slot, whatever the
  counter said before, and no other tenant's runs count towards it.

  The wrong counters and the slot flags are written in SQL. No action sets
  either to an arbitrary value, and a leaked or lost slot is exactly what
  the pass exists to repair.
  """
  # Sync: node_global -- the reconcile pass rewrites every counter it can see, the committing tests' tenants included.
  use Lagrange.Engine.Test.DataCase, async: false
  # guards: agents-runs requirement: the tenant counter moves and can be reconciled
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.TenantAdmission
  alias Lagrange.Engine.Workers.RunReconcileWorker
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Engine.Test.Generators

  import Ecto.Query, only: [from: 2]

  @tag subject: "Lagrange.Engine.Admission/every-tenant-s-counter-equals"
  property "every tenant's counter equals its own slot holders after one pass" do
    check all(
            tenants <-
              list_of(
                tuple({integer(0..9), list_of(boolean(), max_length: 3)}),
                min_length: 1,
                max_length: 6
              ),
            max_runs: 10
          ) do
      expected =
        Enum.map(tenants, fn {counter, holds} ->
          tenant = tenant_with(counter, holds)
          {tenant.id, counter, Enum.count(holds, & &1)}
        end)

      handler = "converge-#{uid()}"
      test = self()

      [event] = Enum.filter(Lagrange.Engine.Telemetry.events(), &(List.last(&1) == :reconciled))

      :telemetry.attach(
        handler,
        event,
        fn _event, measurements, _meta, _config -> send(test, {:reconciled, measurements}) end,
        nil
      )

      assert :ok = RunReconcileWorker.perform(%Oban.Job{args: %{}})
      :telemetry.detach(handler)

      for {tenant_id, _counter, holders} <- expected do
        assert counter(tenant_id) == holders
      end

      # `slots:` is the number of tenants whose counter the pass rewrote:
      # only the wrong ones, the earlier iterations' already right.
      wrong = Enum.count(expected, fn {_id, counter, holders} -> counter != holders end)
      assert_receive {:reconciled, %{slots: ^wrong}}
    end
  end

  defp tenant_with(counter, holds) do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "converge-#{uid()}")
    {:ok, _admission} = Admission.open(tenant.id, authorize?: false)

    for holds? <- holds do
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

      Repo.update_all(
        from(r in "engine_runs", where: r.id == type(^run.id, :binary_id)),
        set: [holds_tenant_slot?: holds?]
      )
    end

    Repo.update_all(
      from(a in "engine_tenant_admissions", where: a.tenant_id == type(^tenant.id, :binary_id)),
      set: [active_runs: counter]
    )

    tenant
  end

  defp counter(tenant_id) do
    TenantAdmission
    |> Ash.Query.for_read(:for_tenant, %{tenant_id: tenant_id})
    |> Ash.read_one!(authorize?: false)
    |> Map.fetch!(:active_runs)
  end

  defp uid, do: System.unique_integer([:positive])
end
