defmodule Axonn.Engine.Scheduling.ConvergenceIsEnqueuedOncePerActiveTenantTest do
  @moduledoc """
  S8 -- `agents/schedule-from-the-resource/S8`.

  `Axonn.Tenancy.ListActiveTenants` (`AshOban.ListTenants`, declared once per
  resource's `oban do ... end` block) is backed by
  `Axonn.Tenancy.list_active_tenants/1` -- the identical source
  `Axonn.Tenancy.Workers.AllTenantsWorker` fans a periodic worker out across, so a
  trigger's tenant fan-out and that worker's cannot name a different set of
  active tenants (task 5b.2).

  ## One job per record, from its own tenant's pass

  `Run` carries no Ash multitenancy of its own
  (`Ash.Resource.Info.multitenancy_strategy/1` is `nil`), so the scheduler's
  per-tenant `Ash.Query.set_tenant/2` does not filter the read by itself.
  `Axonn.Engine.Run.Preparations.OnlyThePassTenant` does, and it narrows
  when the query runs rather than when it is prepared -- AshOban's scheduler
  sets the tenant after `Ash.Query.for_read/4`, so a narrowing done at
  preparation would see no tenant at all.

  This test used to assert one job per `(matching record, active tenant)`
  pair, calling every job but the first a harmless `cancelled`. In production
  that shape was a run enqueued and cancelled seven times a minute without
  end, and it contradicted the requirement's own "none of them observes
  another tenant's rows". So the claim now: every active tenant's pass runs,
  and a matching record is enqueued exactly once, by its own tenant's pass.

  on 2026-09-15, unchanged but for its module name and the loss of its
  `scenario:` tag, until `stop-rescheduling-a-run-the-worker-refuses` changed
  its claim as above. The archived copy stays frozen under Principle X; this
  one is an ordinary suite test.
  """
  use Axonn.Engine.Test.DataCase, async: true
  import Axonn.Engine.Test.SharedHelpers, only: [abandoned_run: 1]
  # guards: agents-runs requirement: convergence is enqueued one tenant at a time
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Ecto.Query

  alias Axonn.Tenancy
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Test.Triggers

  @tag subject:
         "agents-runs/scheduling-convergence-is-enqueued-once-per-active-tenant/one-matching-record-enqueued-exactly"
  test "one matching record is enqueued exactly once, by its own tenant's pass" do
    t1 = Generators.Tenancy.active_tenant()
    t2 = Generators.Tenancy.active_tenant()
    t3 = Generators.Tenancy.active_tenant()

    # `abandoned_run/1` creates its own tenant too (the one the abandoned
    # record itself belongs to) -- read the active set *after* that helper
    # runs, so it is the exact set the fan-out itself sees, not a snapshot
    # taken one tenant short of it.
    abandoned = abandoned_run("s8")

    {:ok, active} = Tenancy.list_active_tenants(authorize?: false)
    active_ids = MapSet.new(active, & &1.id)
    assert MapSet.new([t1.id, t2.id, t3.id]) |> MapSet.subset?(active_ids)

    Triggers.fan_out_trigger!(Axonn.Engine.Run, :abandoned)

    trigger = AshOban.Info.oban_trigger(Axonn.Engine.Run, :abandoned)
    worker_name = Oban.Worker.to_string(trigger.worker)

    jobs =
      Axonn.Platform.TestRepo.all(
        from(j in Oban.Job,
          where: j.worker == ^worker_name and j.state in ["available", "scheduled"]
        )
      )

    jobs_for_record =
      Enum.filter(jobs, fn job -> job.args["primary_key"]["id"] == abandoned.id end)

    assert [job] = jobs_for_record,
           "expected one job, from the record's own tenant's pass, " <>
             "got #{length(jobs_for_record)} across #{MapSet.size(active_ids)} active tenants"

    assert job.args["tenant"] == abandoned.tenant_id
  end

  # --- helpers ----------------------------------------------------------------
end
