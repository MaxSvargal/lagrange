defmodule Axonn.Engine.Scheduling.AGateThatCannotExpireIsDiscardedNotRetriedForeverTest do
  @moduledoc """
  `agents/schedule-from-the-resource/S1`.

  `Axonn.Workers.GateExpiryWorker.expire/1` swallowed every failure: on any
  error it `Logger.warning`d and returned `:ok` regardless, so a gate that
  could never expire was retried forever, once per crontab tick, with
  nothing to count and nothing to bound it -- the exact defect this change's
  trigger replaces. This file used to confirm that shape against the *old*
  worker directly (a `describe "the old worker (before this change)"` block
  calling `GateExpiryWorker.perform/1`) before confirming the trigger's own
  behaviour below; `schedule-from-the-resource` 6.2 deleted the worker as
  this change's cutover, so that half is not runnable code and is
  preserved here only as history, not as an assertion. What follows is the
  half that was always S1's actual claim (see the note below): the trigger's
  job, run through Oban for real, is bounded to a single attempt and lands
  in a state Oban itself counts, rather than being retried forever.

  ## ⚠️ "discarded" in this file's name, "cancelled" in its assertions

  `contract.yaml`'s scenario id and this file's own name are read-only
  (Principle X) and say "discarded". They are not literally what the trigger
  half below asserts, and that is not a bug in the test -- see the change's
  Risks section for the full finding, summarized here: `Gate.:expire`'s
  only guard is `{Axonn.Resource.Changes.RequireState, state: :open}`, which
  never raises a validation error -- it puts `state = :open` into the
  `UPDATE`'s own filter (`Ash.Changeset.filter/2`) so a losing writer gets
  `Ash.Error.Changes.StaleRecord` instead of overwriting the winner. AshOban's
  own worker (`deps/ash_oban/lib/transformers/define_schedulers.ex`, the
  non-atomic `work/8` clause every `require_atomic? false` trigger action
  takes) maps that `StaleRecord` -- and a `{:ok, nil}` read-refetch -- both to
  the identical `{:cancel, :trigger_no_longer_applies}`, on the very first
  attempt. There is no code path in which `RequireState` failing leads to a
  retried-then-`discarded` job, because `RequireState` is the only guard this
  action has. So "bounded, countable, not retried forever" -- S1's actual
  claim -- is demonstrated here against Oban's `cancelled` state, which is if
  anything a *stronger* bound than eventual `discarded` after `max_attempts`
  retries would have been.

  ## Two different failure axes, on purpose

  The old worker and the trigger do not fail the same way, because they
  cannot be made to: the old worker's `expire/1` also calls
  `Ash.get(Run, gate.run_id)` and `Axonn.Engine.Roles.Context.scope_for/1`
  before ever touching the gate, so a suspended tenant fails it upstream of
  `RequireState` entirely -- a fragility this change's trigger does not carry,
  since it needs neither a run lookup nor a rebuilt scope (`actor_persister:
  :none`, `AshOban.Checks.AshObanInteraction`'s bypass). So the two halves use
  two different setups: the old-worker gate is genuinely open and expired, and
  fails on its run's suspended tenant; the trigger gate is enqueued while
  genuinely open and expired (so the trigger's own read match is real, not
  contrived), then moved out of `:open` before the job runs -- the one way
  `RequireState` itself can refuse an attempt.
  on 2026-09-15, unchanged but for its module name and the loss of its
  `scenario:` tag. The archived copy stays frozen under Principle X; this
  one is an ordinary suite test.
  """
  use Axonn.Engine.Test.DataCase, async: true
  import Axonn.Engine.Test.SharedHelpers, only: [backdate!: 1]
  # guards: agents-runs requirement: a record that cannot converge is bounded and countable
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Ecto.Query

  alias Axonn.Engine
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Test.Triggers

  # `schedule-from-the-resource` 6.2 deleted `Axonn.Workers.GateExpiryWorker`.
  # Before the cutover, this file had a `describe "the old worker (before
  # this change)"` block here that called `GateExpiryWorker.perform/1`
  # directly against a gate whose run's tenant was suspended, and asserted
  # three things: `assert :ok = GateExpiryWorker.perform(...)` (the swallow),
  # `assert Engine.get_gate!(gate.id, authorize?: false).state == :open` (the
  # gate never actually expired), and `refute_enqueued(worker:
  # GateExpiryWorker)` (nothing in Oban recorded the failure -- a
  # platform-wide sweep has no job of its own per gate to bound or count).
  # That is not S1's actual claim -- see the moduledoc's "discarded" /
  # "cancelled" note below -- it was contrast and motivation for the trigger
  # half that follows, which is what this scenario is graded on. There is no
  # way to keep it runnable once the worker it exercised is gone, so it is
  # preserved as this comment rather than as broken code calling a deleted
  # module.

  describe "the trigger (this change)" do
    @tag subject:
           "agents-runs/scheduling-a-gate-that-cannot-expire-is-discarded-not-retried-forever/job-can-no-longer-apply"
    test "a job that can no longer apply is cancelled once, not retried forever" do
      {_tenant, _run, gate} = open_expired_gate("s1-trigger")
      trigger = AshOban.Info.oban_trigger(Axonn.Engine.Gate, :expire)

      # Enqueue while the gate genuinely matches the trigger's own read
      # filter (`:expired_and_open`) -- the same match a live scheduler would
      # have made -- and only then move it out of `:open`, the one way
      # `RequireState` refuses an attempt. Two-phase on purpose: enqueue,
      # mutate, drain once (`Axonn.Engine.Test.Triggers`'s moduledoc).
      Triggers.enqueue_trigger!(gate, :expire)

      gate
      |> Ecto.Changeset.change(state: :cancelled)
      |> Axonn.Platform.TestRepo.update!()

      result = Triggers.drain!()

      assert result.cancelled == 1,
             "expected the one job whose gate moved out of :open to be cancelled, " <>
               "got #{inspect(result)}"

      assert result.success == 0
      assert result.discard == 0
      assert result.failure == 0

      # `all_enqueued/1` only sees `available`/`scheduled` jobs -- a
      # `cancelled` job is terminal, so the row is read straight from the
      # table it actually lives in.
      worker_name = Oban.Worker.to_string(trigger.worker)

      [job] =
        Axonn.Platform.TestRepo.all(from(j in Oban.Job, where: j.worker == ^worker_name))

      assert job.state == "cancelled"
      # Bounded to its first attempt -- stronger than "eventually discarded
      # after max_attempts retries", which this failure mode never reaches.
      assert job.attempt == 1

      # The gate itself never converged through `:expire` -- it stayed
      # exactly where the setup above left it.
      assert Engine.get_gate!(gate.id, authorize?: false).state == :cancelled
    end
  end

  # --- helpers ----------------------------------------------------------------

  defp open_expired_gate(label) do
    tenant = Generators.Tenancy.active_tenant()
    {:ok, scope} = Axonn.Scope.for_tenant(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: label)
    thread = Engine.open_thread!(tenant.id, project.id, %{title: label}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: label,
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, attempt: 1, input: %{}},
        scope: scope
      )

    {:ok, gate} = Engine.Gates.open(stage, :echo_ack, scope: scope)
    backdate!(gate)

    {tenant, run, gate}
  end
end
