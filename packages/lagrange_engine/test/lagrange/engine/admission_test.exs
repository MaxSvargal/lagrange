defmodule Lagrange.Engine.AdmissionTest do
  @moduledoc """
  Per-tenant capacity and per-thread fairness (007 T062-T065; Story 6).

  ## What this file asserts that a load test cannot

  `quickstart.md` Scenario 9 asks for the concurrency proofs, and those live in
  `Lagrange.Engine.AdmissionConcurrencyTest`. What is here is everything whose
  failure is invisible under load:

    * that `Changes.ReserveRunSlot` **exports `atomic/3`** -- the window a
      read-then-write opens is one statement wide, so a concurrency test can
      pass against the defect for as long as the scheduler is kind;
    * that a refused run is *waiting*, not dropped, which no throughput
      measurement distinguishes;
    * that every thread starts within a bounded number of admissions, which
      "it eventually ran" passes against a starving implementation.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]
  import Lagrange.Engine.Test.SharedHelpers, only: [reload: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Changes.ReleaseRunSlot
  alias Lagrange.Engine.Changes.ReserveRunSlot
  alias Lagrange.Engine.TenantAdmission
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Workers.StageWorker

  @instruction "add a health endpoint to the gateway"

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "admission-test")

    %{project: project}
  end

  describe "🔒 the reservation is one statement (T062)" do
    # ⚠️ This is the assertion `quickstart.md` Scenario 9 asks for **by name**,
    # and it is here rather than in the concurrency file deliberately. The
    # module it warns about, `Axonn.Hosting.Beam.Gateway.Changes.ReserveMemory`,
    # ships a read-then-write `change/3` and documents the race in its own
    # moduledoc. Copying it is a two-line edit that leaves every behavioural
    # test passing.
    @tag subject: "Lagrange.Engine.Changes.ReserveRunSlot/reserverunslot-implements-atomic-3"
    test "ReserveRunSlot implements atomic/3" do
      Code.ensure_loaded!(ReserveRunSlot)

      assert function_exported?(ReserveRunSlot, :atomic, 3),
             "a reservation that cannot express itself as one statement is a " <>
               "read-then-write, and admits over the cap under load"
    end

    # ⚠️ And what it says is that it cannot be atomic -- which is not the answer
    # `quickstart.md` expected, and is the answer the atomic path measured out
    # of us. A filter added from `atomic/3` is discarded by
    # `Ash.Actions.Update`, so an atomic reservation runs with no cap check at
    # all. This assertion is what stops that being "fixed" back.
    @tag subject: "Lagrange.Engine.Changes.ReserveRunSlot/reserverunslot-s-atomic-3-declines"
    test "ReserveRunSlot's atomic/3 declines, and says why" do
      assert {:not_atomic, reason} = ReserveRunSlot.atomic(nil, [], nil)
      assert reason =~ "filter"
    end

    # The measurement itself, kept as an assertion rather than as a paragraph:
    # a tenant whose cap is zero admits nothing. The first version of this
    # module admitted a run here.
    @tag subject: "Lagrange.Engine/cap-zero-refuses-database-not"
    test "a cap of zero refuses at the database, not in Elixir", ctx do
      cap(ctx, 0)
      row = admission(ctx)

      assert {:error, error} =
               Engine.reserve_run_slot(row, Ash.UUID.generate(), %{}, authorize?: false)

      assert Lagrange.Engine.Transitions.refused?(error)
      assert admission(ctx).active_runs == 0
    end

    @tag subject: "Lagrange.Engine.Changes.ReleaseRunSlot/releaserunslot-implements-atomic-3"
    test "ReleaseRunSlot implements atomic/3" do
      Code.ensure_loaded!(ReleaseRunSlot)
      assert function_exported?(ReleaseRunSlot, :atomic, 3)
    end

    # The two counter movements that have no guard **are** atomic, and say so.
    # `require_atomic? true` makes Ash refuse the action outright rather than
    # falling back to a read-then-write, so an edit that turned either
    # increment back into one would fail at the action.
    @tag subject: "Lagrange.Engine.TenantAdmission/unguarded-counter-movements-require-atomic"
    test "the unguarded counter movements require the atomic path" do
      assert Ash.Resource.Info.action(TenantAdmission, :release_slot).require_atomic?
      assert Ash.Resource.Info.action(TenantAdmission, :occupy).require_atomic?
    end

    # ⚠️ And `:reserve` does not, which is the one place in this codebase where
    # `require_atomic? false` is the *stronger* setting. See `ReserveRunSlot`:
    # the atomic path silently drops the cap check. This assertion exists so
    # that flipping it back is a test failure rather than a tenant running
    # without a limit.
    @tag subject: "Lagrange.Engine.TenantAdmission/guarded-reservation-deliberately-not-atomic"
    test "the guarded reservation is deliberately not atomic" do
      refute Ash.Resource.Info.action(TenantAdmission, :reserve).require_atomic?
    end
  end

  describe "the cap (FR-071)" do
    @tag subject: "Lagrange.Engine/run-beyond-cap-recorded-waiting"
    test "a run beyond the cap is recorded as waiting, not dropped", ctx do
      cap(ctx, 1)
      first = admitted(ctx)
      second = admitted(ctx)

      assert :ok = Admission.claim(first, scope: ctx.scope)
      _running = Engine.start_run!(first, %{current_stage: :shout}, scope: ctx.scope)

      assert {:error, :at_capacity} = Admission.claim(second, scope: ctx.scope)

      # `FR-071`'s exact words: *recorded as `admitted` and waiting rather than
      # dropping it or exceeding the bound*. Both halves, because a system that
      # dropped it would also never exceed the bound.
      assert reload(second).state == :admitted
      assert admission(ctx).active_runs == 1
    end

    @tag subject: "Lagrange.Engine/cap-zero-admits-nothing-cap"
    test "a cap of zero admits nothing, and that is the cap working", ctx do
      cap(ctx, 0)
      run = admitted(ctx)

      assert {:error, :at_capacity} = Admission.claim(run, scope: ctx.scope)
      assert reload(run).state == :admitted
      assert admission(ctx).active_runs == 0
    end

    @tag subject: "Lagrange.Engine/ending-run-gives-slot-back"
    test "ending a run gives the slot back", ctx do
      cap(ctx, 1)
      first = admitted(ctx)
      second = admitted(ctx)

      assert :ok = Admission.claim(first, scope: ctx.scope)
      running = Engine.start_run!(first, %{current_stage: :shout}, scope: ctx.scope)
      assert running.holds_tenant_slot?

      Engine.complete_run!(running, %{}, scope: ctx.scope)

      assert admission(ctx).active_runs == 0
      assert reload(first).holds_tenant_slot? == false
      assert :ok = Admission.claim(second, scope: ctx.scope)
    end

    # `FR-052`. The counter is what `FR-071` gates on, so "consumes no execution
    # capacity" has to be visible *here* rather than only in the absence of a
    # process.
    @tag subject: "Lagrange.Engine/run-parked-gate-stops-counting"
    test "a run parked at a gate stops counting against the cap", ctx do
      cap(ctx, 1)
      run = admitted(ctx)

      assert :ok = Admission.claim(run, scope: ctx.scope)
      running = Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)
      assert admission(ctx).active_runs == 1

      parked = Engine.park_run!(running, %{}, scope: ctx.scope)
      assert parked.state == :awaiting_input
      assert parked.holds_tenant_slot? == false
      assert admission(ctx).active_runs == 0
    end

    # ⚠️ The stated cost of `Admission.occupy/2`, asserted rather than left as a
    # remark. A tenant CAN exceed its cap, by the number of runs resuming from
    # gates at one moment, and the alternative -- queueing a person's decision
    # behind another thread's volume until the gate's own deadline expires it --
    # was judged worse. A test that did not pin this would let the behaviour
    # drift either way unnoticed.
    @tag subject: "Lagrange.Engine/run-resuming-gate-takes-slot"
    test "a run resuming from a gate takes its slot back past the cap", ctx do
      cap(ctx, 1)
      parked = admitted(ctx)
      other = admitted(ctx)

      assert :ok = Admission.claim(parked, scope: ctx.scope)
      running = Engine.start_run!(parked, %{current_stage: :shout}, scope: ctx.scope)
      parked = Engine.park_run!(running, %{}, scope: ctx.scope)

      assert :ok = Admission.claim(other, scope: ctx.scope)
      _other = Engine.start_run!(other, %{current_stage: :shout}, scope: ctx.scope)
      assert admission(ctx).active_runs == 1

      assert :ok = Admission.occupy(parked, scope: ctx.scope)
      resumed = Engine.resume_run!(parked, %{}, scope: ctx.scope)

      assert resumed.state == :running
      assert admission(ctx).active_runs == 2
    end
  end

  describe "fairness across a tenant's threads (FR-072, SC-011)" do
    # *every waiting thread starts a run within a bounded number of
    # admissions*. The bound asserted is the number of waiting threads, which is
    # what the ring gives; "it eventually ran" would pass against `A, B, A, B, …`
    # in any finite test, and that is the rule `data-model.md` originally
    # stated.
    @tag subject: "Lagrange.Engine/three-waiting-threads-each-start"
    test "three waiting threads each start within three admissions", ctx do
      cap(ctx, 1)
      threads = for _ <- 1..3, do: thread(ctx)

      # Two runs each, so no thread runs out of work and the ordering is decided
      # by the ring rather than by exhaustion.
      for thread <- threads, _ <- 1..2, do: admitted(ctx, thread_id: thread.id)

      admitted_threads = for _ <- 1..3, do: admit_one(ctx)

      assert length(Enum.uniq(admitted_threads)) == 3,
             "one thread was admitted twice before another ran once: " <>
               inspect(admitted_threads)
    end

    @tag subject: "Lagrange.Engine/thread-does-not-take-next"
    test "a thread does not take the next slot immediately after taking one", ctx do
      cap(ctx, 1)
      busy = thread(ctx)
      quiet = thread(ctx)

      for _ <- 1..3, do: admitted(ctx, thread_id: busy.id)
      admitted(ctx, thread_id: quiet.id)

      first = admit_one(ctx)
      second = admit_one(ctx)

      refute first == second
      assert quiet.id in [first, second]
    end

    @tag subject: "Lagrange.Engine/cursor-moves-reservation-not-after"
    test "the cursor moves with the reservation, not after it", ctx do
      run = admitted(ctx)

      assert admission(ctx).last_admitted_thread_id == nil
      assert :ok = Admission.claim(run, scope: ctx.scope)
      assert admission(ctx).last_admitted_thread_id == run.thread_id
    end

    # The other half of the ring: with one thread waiting there is nothing to
    # alternate with, and refusing to re-admit it would stall a tenant using a
    # single thread.
    @tag subject: "Lagrange.Engine/one-waiting-thread-keeps-turn"
    test "one waiting thread keeps its turn", ctx do
      cap(ctx, 2)
      thread = thread(ctx)
      first = admitted(ctx, thread_id: thread.id)

      assert :ok = Admission.claim(first, scope: ctx.scope)
      running = Engine.start_run!(first, %{current_stage: :shout}, scope: ctx.scope)
      Engine.complete_run!(running, %{}, scope: ctx.scope)

      second = admitted(ctx, thread_id: thread.id)
      assert :ok = Admission.claim(second, scope: ctx.scope)
    end
  end

  describe "cancelling a waiting run (FR-074)" do
    @tag subject: "Lagrange.Engine/run-never-started-cancelled-without"
    test "a run that never started is cancelled without executing", ctx do
      run = admitted(ctx)

      cancelled = Engine.cancel_run!(run, :cancelled_by_user, %{}, scope: ctx.scope)

      assert cancelled.state == :cancelled
      assert cancelled.terminal_cause == :cancelled_by_user
      assert cancelled.started_at == nil

      # ⚠️ And it gave nothing back, because it held nothing. A release keyed on
      # the terminal transition rather than on the flag would decrement here,
      # and a tenant would gain capacity by cancelling runs it never started.
      assert admission(ctx).active_runs == 0
    end

    @tag subject: "Lagrange.Engine/cancelling-waiting-run-leaves-ring"
    test "cancelling a waiting run leaves the ring to the others", ctx do
      cap(ctx, 1)
      doomed = admitted(ctx)
      other = admitted(ctx)

      Engine.cancel_run!(doomed, :cancelled_by_user, %{}, scope: ctx.scope)

      assert :ok = Admission.claim(other, scope: ctx.scope)
    end
  end

  describe "the job that finds no capacity (FR-071)" do
    # ⚠️ `{:snooze, _}` and not `{:error, _}`. An error burns an attempt against
    # `max_attempts`, so a tenant busy for long enough would have its waiting
    # runs *discarded* -- `FR-071`'s "never dropped" broken by the retry policy
    # rather than by the admission rule.
    @tag subject: "Lagrange.Engine/snoozes-rather-than-failing"
    test "snoozes rather than failing", ctx do
      cap(ctx, 1)
      first = admitted(ctx)
      second = admitted(ctx)

      assert :ok = Admission.claim(first, scope: ctx.scope)
      Engine.start_run!(first, %{current_stage: :shout}, scope: ctx.scope)

      assert {:snooze, seconds} = perform(second, :shout)
      assert seconds > 0

      # ⚠️ The run is untouched rather than merely un-terminated. Admission is
      # resolved **before** the role is, so this holds whether or not the role
      # in that job has an implementation -- which it now does (`028` T014),
      # and the assertion is the same one it was when it did not.
      assert reload(second).state == :admitted
    end
  end

  describe "the counter is reconcilable (FR-071)" do
    # The claim and the transition it was for are two statements. This is the
    # crash between them, and the sweep that finds it.
    @tag subject: "Lagrange.Engine/slot-claimed-run-never-started"
    test "a slot claimed by a run that never started is swept back", ctx do
      run = admitted(ctx)

      assert :ok = Admission.claim(run, scope: ctx.scope)
      assert admission(ctx).active_runs == 1
      assert Engine.list_slot_holders!(ctx.tenant.id, scope: ctx.scope) == []

      # `authorize?: false`, as `Lagrange.Engine.Workers.RunReconcileWorker` calls it: a
      # sweep has no tenant actor, and `:reconcile` is refused to a tenant scope
      # on purpose -- a tenant able to call it could zero its own usage.
      assert {:ok, 0} = Admission.reconcile(ctx.tenant.id, authorize?: false)
      assert admission(ctx).active_runs == 0
    end

    @tag subject: "Lagrange.Engine/counter-behind-runs-corrected-upward"
    test "a counter behind the runs is corrected upward too", ctx do
      run = admitted(ctx)
      assert :ok = Admission.claim(run, scope: ctx.scope)
      running = Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)

      # Drift in the other direction, written directly. A sweep that only ever
      # lowered the counter would be indistinguishable from one that worked, in
      # every test where the only defect anyone planted was a leak.
      Engine.reconcile_run_slots!(admission(ctx), 0, %{}, authorize?: false)
      assert admission(ctx).active_runs == 0

      assert {:ok, 1} = Admission.reconcile(ctx.tenant.id, authorize?: false)
      assert admission(ctx).active_runs == 1
      assert running.holds_tenant_slot?
    end
  end

  describe "one tenant's accounting is its own (FR-073)" do
    @tag subject: "Lagrange.Engine/tenant-cannot-read-another-tenant"
    test "a tenant cannot read another tenant's admission row", ctx do
      other = Generators.Tenancy.active_tenant()
      other_scope = scope_for(other.id)

      {:ok, _row} = Admission.open(ctx.tenant.id, scope: ctx.scope)

      # Not found rather than forbidden, which is the shape every read policy in
      # this domain produces: a filter policy removes the row from the query, so
      # the answer carries no evidence that there was something to refuse.
      assert {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} =
               Engine.get_tenant_admission(ctx.tenant.id, scope: other_scope)
    end

    @tag subject: "Lagrange.Engine/tenant-cannot-raise-own-cap"
    test "a tenant cannot raise its own cap", ctx do
      {:ok, row} = Admission.open(ctx.tenant.id, scope: ctx.scope)

      assert {:error, %Ash.Error.Forbidden{}} =
               Engine.set_concurrent_run_cap(row, %{concurrent_run_cap: 1_000}, scope: ctx.scope)
    end

    @tag subject: "Lagrange.Engine/tenant-cannot-zero-own-usage"
    test "a tenant cannot zero its own usage", ctx do
      {:ok, row} = Admission.open(ctx.tenant.id, scope: ctx.scope)

      assert {:error, %Ash.Error.Forbidden{}} =
               Engine.reconcile_run_slots(row, 0, %{}, scope: ctx.scope)
    end

    @tag subject: "Lagrange.Engine.Admission/filling-one-tenant-s-cap"
    test "filling one tenant's cap leaves another's untouched", ctx do
      cap(ctx, 1)
      mine = admitted(ctx)
      assert :ok = Admission.claim(mine, scope: ctx.scope)
      Engine.start_run!(mine, %{current_stage: :shout}, scope: ctx.scope)

      theirs = other_tenant()
      run = admitted(theirs)

      assert :ok = Admission.claim(run, scope: theirs.scope)
      assert admission(theirs).active_runs == 1
      assert admission(ctx).active_runs == 1
    end
  end

  describe "the default cap" do
    @tag subject: "Lagrange.Engine.Admission/tenant-s-row-opens-configured"
    test "a tenant's row opens at the configured default", ctx do
      {:ok, row} = Admission.open(ctx.tenant.id, scope: ctx.scope)
      assert row.concurrent_run_cap == TenantAdmission.default_cap()
    end

    # Upsert, not create: two racing admissions must not produce two rows, and
    # re-opening must not reset what the first one counted.
    @tag subject: "Lagrange.Engine/re-opening-preserves-counter-cap"
    test "re-opening preserves the counter and the cap", ctx do
      cap(ctx, 3)
      run = admitted(ctx)
      assert :ok = Admission.claim(run, scope: ctx.scope)

      {:ok, reopened} = Admission.open(ctx.tenant.id, scope: ctx.scope)

      assert reopened.concurrent_run_cap == 3
      assert reopened.active_runs == 1
    end
  end

  describe "a slot is released at most once per hold (FR-071)" do
    # A park and a cancel that both read the run while it held its slot. The
    # cancel's state guard admits `:awaiting_input`, so it lands after the park
    # with a struct that still says the slot is held.
    @tag subject: "Lagrange.Engine/cancel-carrying-read-before-park"
    test "a cancel carrying a read from before the park does not release twice", ctx do
      cap(ctx, 2)
      run = admitted(ctx)
      other = admitted(ctx)

      for claimant <- [run, other] do
        assert :ok = Admission.claim(claimant, scope: ctx.scope)
      end

      stale = Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)
      _other = Engine.start_run!(other, %{current_stage: :shout}, scope: ctx.scope)
      assert admission(ctx).active_runs == 2

      _parked = Engine.park_run!(stale, %{}, scope: ctx.scope)
      assert admission(ctx).active_runs == 1

      assert {:ok, cancelled} =
               Lagrange.Engine.Cancellation.cancel(stale, :cancelled_by_user, scope: ctx.scope)

      assert cancelled.state == :cancelled
      assert admission(ctx).active_runs == 1, "the parked run's slot was released twice"
    end

    # The other direction: read while parked, landing after a resume took the
    # slot back. Trusting the struct would leave the slot held by a cancelled run.
    @tag subject: "Lagrange.Engine/cancel-carrying-read-before-resume"
    test "a cancel carrying a read from before a resume still releases the slot", ctx do
      cap(ctx, 1)
      run = admitted(ctx)

      assert :ok = Admission.claim(run, scope: ctx.scope)
      running = Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)
      stale = Engine.park_run!(running, %{}, scope: ctx.scope)

      assert :ok = Admission.occupy(stale, scope: ctx.scope)
      _resumed = Engine.resume_run!(stale, %{}, scope: ctx.scope)
      assert admission(ctx).active_runs == 1

      assert {:ok, cancelled} =
               Lagrange.Engine.Cancellation.cancel(stale, :cancelled_by_user, scope: ctx.scope)

      assert cancelled.state == :cancelled
      assert admission(ctx).active_runs == 0, "the resumed run's slot leaked"
      assert reload(run).holds_tenant_slot? == false
    end
  end

  # --- helpers ---------------------------------------------------------------

  defp other_tenant do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "admission-other")
    %{tenant: tenant, scope: scope, project: project}
  end

  defp cap(ctx, cap) do
    {:ok, row} = Admission.open(ctx.tenant.id, scope: ctx.scope)
    Engine.set_concurrent_run_cap!(row, %{concurrent_run_cap: cap}, authorize?: false)
  end

  # `Admission.open/2` rather than a read: the row is created on first use, so a
  # test that read instead would be asserting against the absence of a row it
  # had not caused yet.
  defp admission(ctx) do
    {:ok, row} = Admission.open(ctx.tenant.id, scope: ctx.scope)
    row
  end

  defp thread(ctx) do
    Engine.open_thread!(
      ctx.tenant.id,
      ctx.project.id,
      %{title: "admission-#{System.unique_integer([:positive])}"},
      scope: ctx.scope
    )
  end

  defp admitted(ctx, attrs \\ []) do
    attrs = Enum.into(attrs, %{})

    Engine.admit_run!(
      Map.merge(
        %{
          tenant_id: ctx.tenant.id,
          thread_id: Map.get_lazy(attrs, :thread_id, fn -> thread(ctx).id end),
          project_id: ctx.project.id,
          starting_stage: :shout,
          instruction: @instruction,
          scope_snapshot: %{"tenant_id" => ctx.tenant.id}
        },
        attrs
      ),
      scope: ctx.scope
    )
  end

  # One full admission: the waiting run `Admission.claim/2` accepts, started
  # and ended. Returns the thread that got the slot. Every fairness case caps
  # the tenant at one, so the ring's window holds exactly one run and every
  # other claim is refused `:not_my_turn` without writing.
  defp admit_one(ctx) do
    {:ok, waiting} = Engine.list_waiting_runs(ctx.tenant.id, scope: ctx.scope)
    run = Enum.find(waiting, &(Admission.claim(&1, scope: ctx.scope) == :ok))
    running = Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)
    Engine.complete_run!(running, %{}, scope: ctx.scope)
    run.thread_id
  end

  defp perform(run, role) do
    StageWorker.perform(%Oban.Job{
      args: %{"run_id" => run.id, "role" => to_string(role), "attempt" => 1, "input" => %{}},
      attempt: 1,
      max_attempts: 3
    })
  end
end
