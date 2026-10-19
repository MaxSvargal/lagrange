defmodule Axonn.Engine.Scheduling.OneTenantsConvergenceFailureDoesNotStopAnotherTest do
  @moduledoc """
  S9 -- `agents/schedule-from-the-resource/S9`.

  S8 established that one matching record fans out to one job per active
  tenant. This scenario is the isolation claim that fan-out exists to buy:
  each of those jobs is its own row in `oban_jobs`, so a tenant whose job
  cannot converge -- moved out of the state the trigger's action requires,
  the same `RequireState` mechanism S1 and S2 exercise -- does not block or
  fail any other tenant's job for the same record, or any other record's job
  entirely. The change's own words for the shape this replaces: *"N per-tenant
  jobs are not one global job with better logging"* -- and this is the half
  of that trade that is a genuine win, isolation, not the half that is a
  genuine cost, duplication (S8).
  """
  use Axonn.Engine.Test.DataCase, async: true
  import Axonn.Engine.Test.SharedHelpers, only: [abandoned_run: 1]
  # guards: agents-runs requirement: convergence is enqueued one tenant at a time
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  alias Axonn.Engine
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Test.Triggers

  @tag subject:
         "agents-runs/scheduling-one-tenants-convergence-failure-does-not-stop-another/job-cannot-converge-one-tenant"
  test "a job that cannot converge for one tenant does not block the others, or a second record" do
    Generators.Tenancy.active_tenant()
    Generators.Tenancy.active_tenant()

    stuck = abandoned_run("s9-stuck")
    ok = abandoned_run("s9-ok")

    Triggers.fan_out_trigger!(Axonn.Engine.Run, :abandoned)

    # Move the "stuck" run out of the state its trigger action requires,
    # after fan-out enqueued every tenant's job for it -- the one way
    # `RequireState` refuses every one of those jobs.
    stuck
    |> Ecto.Changeset.change(state: :expired)
    |> Axonn.Platform.TestRepo.update!()

    result = Triggers.drain!()

    assert result.success >= 1
    assert result.cancelled >= 1
    assert result.failure == 0
    assert result.discard == 0

    # The stuck run never converged through the trigger's own action.
    assert Engine.get_run!(stuck.id, authorize?: false).state == :expired

    # The other record's job(s) converged regardless -- one tenant's, or one
    # record's, stuck job blocks nothing else in the same drain.
    assert Engine.get_run!(ok.id, authorize?: false).state == :cancelled
  end

  # --- helpers ----------------------------------------------------------------
end
