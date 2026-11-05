defmodule Lagrange.Engine.AgentRunStrandedTest do
  @moduledoc """
  `:stranded` is the definition of stranded, not a query that happens to find
  some stranded runs (`agents` — "Every run reaches a terminal state, and a
  sweep is what guarantees it"). So the grading here is a biconditional
  generated over what can hold a run open, rather than one hand-built row per
  case: the read returns a run **if and only if** nothing holds it and it has
  not moved since the cutoff.

  Three things hold a run open, and the generator builds every combination of
  them plus none: an open gate (a question a person can still answer), a stage
  with no `finished_at` (work still running), and an attached sandbox. The
  case `agents` calls out specially — "a run waiting at a question is left
  alone" — is therefore generated rather than asserted once, and so is a
  holder combination nobody thought to write a test for.
  """
  # Sync: shared_sandbox -- commits past the sandbox, so a reader across tenants sees its rows
  use Lagrange.Engine.Test.DataCase, async: false
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Test.Generators

  @instruction "add a health endpoint to the gateway"

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "stranded-test")

    %{project: project}
  end

  describe "🔒 the read is the definition of stranded (agents, D1)" do
    @tag subject: "Lagrange.Engine.Admission/run-returned-exactly-when-nothing"
    property "a run is returned exactly when nothing holds it open" do
      ctx = context()

      check all(
              gate? <- StreamData.boolean(),
              stage? <- StreamData.boolean(),
              sandbox? <- StreamData.boolean(),
              max_runs: 24
            ) do
        run = held_run(ctx, gate?: gate?, stage?: stage?, sandbox?: sandbox?)

        held? = gate? or stage? or sandbox?

        assert swept?(run) == not held?,
               """
               The read disagrees with the definition for
               gate?=#{gate?} stage?=#{stage?} sandbox?=#{sandbox?}:
               it #{if swept?(run), do: "returned", else: "did not return"} the run.
               """
      end
    end

    # The property above holds trivially if the read returns nothing at all, or
    # everything.
    @tag subject: "Lagrange.Engine.Admission/read-has-both-answers-give"
    test "the read has both answers to give" do
      ctx = context()

      assert swept?(held_run(ctx, gate?: false, stage?: false, sandbox?: false))
      refute swept?(held_run(ctx, gate?: true, stage?: false, sandbox?: false))
    end

    @tag subject: "Lagrange.Engine.Admission/run-parked-open-gate-left"
    test "🔒 a run parked at an open gate is left alone however long it waits" do
      ctx = context()

      run = held_run(ctx, gate?: true, stage?: false, sandbox?: false)

      # A cutoff a year out: no threshold this sweep could adopt would reach
      # past it, so what excludes the run is the open gate and nothing else.
      refute swept?(run, DateTime.add(DateTime.utc_now(), 365, :day))
    end

    @tag subject: "Lagrange.Engine.Admission/run-has-moved-since-cutoff"
    test "🔒 a run that has moved since the cutoff is left alone" do
      ctx = context()

      run = held_run(ctx, gate?: false, stage?: false, sandbox?: false)

      refute swept?(run, DateTime.add(DateTime.utc_now(), -1, :hour)),
             "a run that moved after the cutoff was swept, so the bound is not read"
    end

    @tag subject: "Lagrange.Engine.Admission/run-already-terminal-state-not"
    test "🔒 a run already in a terminal state is not swept again" do
      ctx = context()

      run =
        ctx
        |> held_run(gate?: false, stage?: false, sandbox?: false)
        |> Engine.cancel_run!(:cancelled_by_user, %{}, scope: ctx.scope)

      refute swept?(run)
    end
  end

  describe "🔒 the sweep's write refuses a run that moved underneath it (D1, 4.2)" do
    @tag :committing
    @tag subject: "Lagrange.Engine.Admission/run-concurrently-against-live-cancellation"
    test "🔒 run concurrently against a live cancellation, exactly one commits" do
      ctx = context()
      LagrangeTestKit.Database.committing_tenant(Lagrange.Platform.TestRepo, ctx.tenant.id)

      # ⚠️ Twenty-five times, for the reason `Lagrange.Engine.GatesTest`'s
      # concurrent case gives: a race guarded by a single attempt is a coin
      # toss reported as a verdict. The defect this pairing exists to stop --
      # `transition_state`'s guard sitting in a subquery `READ COMMITTED` does
      # not re-evaluate -- showed at roughly one attempt in three there.
      for attempt <- 1..25 do
        run = held_run(ctx, gate?: false, stage?: false, sandbox?: false)

        strand =
          Task.async(fn ->
            :ok = Ecto.Adapters.SQL.Sandbox.checkout(Lagrange.Platform.TestRepo, sandbox: false)
            Engine.strand_run(run, scope: ctx.scope)
          end)

        cancel =
          Task.async(fn ->
            :ok = Ecto.Adapters.SQL.Sandbox.checkout(Lagrange.Platform.TestRepo, sandbox: false)
            Engine.cancel_run(run, :cancelled_by_user, %{}, scope: ctx.scope)
          end)

        # No deadline of its own: two short transactions take what the
        # machine gives them, and a real hang meets the test's timeout.
        [stranded, cancelled] = Task.await_many([strand, cancel], :infinity)

        final = Ash.get!(Run, run.id, authorize?: false)

        winners = Enum.count([stranded, cancelled], &match?({:ok, _}, &1))

        assert winners == 1,
               """
               attempt #{attempt}: #{winners} of the two writes committed.
               Both committing means the sweep overwrote an ending a person
               caused; neither means the run was left open.
                 strand:  #{inspect(stranded)}
                 cancel:  #{inspect(cancelled)}
                 row:     #{final.state} / #{inspect(final.terminal_cause)}
               """

        # The row agrees with whichever one reported success -- a winner that
        # is not the row's own ending is the collapse the guard prevents.
        case stranded do
          {:ok, _} ->
            assert final.state == :failed and final.terminal_cause == :stranded,
                   "attempt #{attempt}: strand won and the row says #{final.state}"

          {:error, _} ->
            assert final.state == :cancelled and final.terminal_cause == :cancelled_by_user,
                   "attempt #{attempt}: cancel won and the row says #{final.state}"
        end
      end
    end

    @tag subject: "Lagrange.Engine.Admission/swept-ending-platform-s-own"
    test "🔒 the swept ending is the platform's own cause" do
      ctx = context()

      run = held_run(ctx, gate?: false, stage?: false, sandbox?: false)

      assert {:ok, stranded} = Engine.strand_run(run, scope: ctx.scope)

      assert stranded.state == :failed
      assert stranded.terminal_cause == :stranded
      refute is_nil(stranded.terminated_at)
    end

    # `agents/FR-229`: a strand is visible in the log, not only in the row.
    @tag subject: "Lagrange.Engine.Admission/strand-logged-run-tenant-cause"
    test "a strand is logged with its run, tenant and cause" do
      ctx = context()
      run = held_run(ctx, gate?: false, stage?: false, sandbox?: false)

      log =
        ExUnit.CaptureLog.capture_log([level: :warning], fn ->
          assert {:ok, _stranded} = Engine.strand_run(run, scope: ctx.scope)
        end)

      assert log =~ "stranded run #{run.id}"
      assert log =~ "tenant #{ctx.tenant.id}"
      assert log =~ "cause stranded from running"
    end

    # ⚠️ The struct handed to `strand_run/2` is deliberately STALE: it is the
    # row as the sweep read it, and the cancellation lands on a reloaded copy
    # afterwards. That is the sweep's actual shape -- select, then write
    # moments later -- and it is the only shape in which the guard is
    # observable. Handing it a fresh terminal struct instead would be refused
    # by `transition_state`'s in-memory check, which is not what this asserts.
    @tag subject: "Lagrange.Engine.Admission/run-ended-under-sweep-refused"
    test "🔒 a run that ended under the sweep is refused by the state guard" do
      ctx = context()

      stale = held_run(ctx, gate?: false, stage?: false, sandbox?: false)

      Run
      |> Ash.get!(stale.id, authorize?: false)
      |> Engine.cancel_run!(:cancelled_by_user, %{}, scope: ctx.scope)

      assert {:error, error} = Engine.strand_run(stale, scope: ctx.scope)

      # The guard's own signature. Without `RequireState` the write reaches the
      # database and is stopped one layer lower, by `RunEvent`'s partial unique
      # index on the terminal event -- a duplicate-key error, which says a
      # second event was written rather than that a second ending was refused.
      assert Enum.any?(List.wrap(error.errors), &match?(%Ash.Error.Changes.StaleRecord{}, &1)),
             "the ending was not refused by the state guard: " <> inspect(error)

      final = Ash.get!(Run, stale.id, authorize?: false)
      assert final.state == :cancelled
      assert final.terminal_cause == :cancelled_by_user
    end
  end

  describe "🔒 the sweep is scheduled by the resource, not by a caller (4.3)" do
    @tag subject: "Lagrange.Engine/declared-trigger-ends-stranded-run"
    test "the declared trigger ends a stranded run and leaves a held one alone", ctx do
      stranded = held_run(ctx, gate?: false, stage?: false, sandbox?: false)
      held = held_run(ctx, gate?: true, stage?: false, sandbox?: false)

      # Reached through the generated scheduler, so the cutoff is the read's
      # own default and no argument can be passed in -- the rows are aged
      # instead, to the twenty minutes the incident this sweep exists for
      # actually sat. Ageing the row rather than shrinking the bound and
      # sleeping keeps the test's meaning ("nothing has touched this run for
      # twenty minutes") and leaves nothing to a clock.
      age!(stranded, 20)
      age!(held, 20)

      assert %{failure: 0, discard: 0} =
               AshOban.Test.schedule_and_run_triggers({Run, :stranded})

      ended = Ash.get!(Run, stranded.id, authorize?: false)
      assert ended.state == :failed
      assert ended.terminal_cause == :stranded
      assert ended.terminated_at

      # The gate is the run's own reason to still be waiting, and the deadline
      # that ends that wait is the gate's, not this sweep's.
      assert Ash.get!(Run, held.id, authorize?: false).state == :awaiting_input
    end
  end

  describe "🔒 every tenant's pass judges its own runs (2026-09-21 incident)" do
    # MEASURED in production: the trigger fans out once per active tenant, and
    # `Gate`'s tenant scoping made another tenant's pass blind to this
    # run's open gate -- so it stranded a run a person was about to answer.
    # A second active tenant is the whole precondition; one tenant hides it.
    @tag subject: "Lagrange.Engine/run-parked-open-gate-survives"
    test "🔒 a run parked at an open gate survives another tenant's pass", ctx do
      _other = Generators.Tenancy.active_tenant()

      held = held_run(ctx, gate?: true, stage?: false, sandbox?: false)
      age!(held, 20)

      assert %{failure: 0, discard: 0} =
               AshOban.Test.schedule_and_run_triggers({Run, :stranded})

      assert Ash.get!(Run, held.id, authorize?: false).state == :awaiting_input
    end

    @tag subject: "Lagrange.Engine.Admission/pass-tenant-returns-only-tenant"
    test "a pass with a tenant returns only that tenant's runs", ctx do
      other = context()
      mine = held_run(ctx, gate?: false, stage?: false, sandbox?: false)
      theirs = held_run(other, gate?: false, stage?: false, sandbox?: false)

      ids =
        Run
        |> Ash.Query.for_read(
          :stranded,
          %{stale_before: DateTime.add(DateTime.utc_now(), 1, :minute)},
          tenant: ctx.tenant.id,
          authorize?: false
        )
        |> Ash.read!()
        |> Enum.map(& &1.id)

      assert mine.id in ids
      refute theirs.id in ids
    end
  end

  describe "🔒 a run whose transcript is still moving is not stranded" do
    # A fan-out stage streams its variants as run events and never writes the
    # run row: in production the run's `updated_at` was eleven minutes old
    # while a variant was still streaming into it.
    @tag subject: "Lagrange.Engine/recent-event-holds-run-whose"
    test "a recent event holds a run whose row has not moved", ctx do
      run = held_run(ctx, gate?: false, stage?: false, sandbox?: false)
      age!(run, 20)

      {:ok, _event} =
        Engine.emit_run_event(
          %{run_id: run.id, kind: :harness_event, payload: %{"subtype" => "thinking_tokens"}},
          scope: ctx.scope
        )

      refute swept?(run, DateTime.add(DateTime.utc_now(), -10, :minute))

      # The same run, the same cutoff, once the event is old too.
      age!(run, 20)
      assert swept?(run, DateTime.add(DateTime.utc_now(), -10, :minute))
    end
  end

  describe "🔒 the sweep is safe to run twice (4.5)" do
    @tag subject: "Lagrange.Engine/run-already-ended-keeps-state"
    test "a run it already ended keeps the state and cause of the first pass", ctx do
      stranded = held_run(ctx, gate?: false, stage?: false, sandbox?: false)
      age!(stranded, 20)

      assert %{failure: 0, discard: 0} =
               AshOban.Test.schedule_and_run_triggers({Run, :stranded})

      first = Ash.get!(Run, stranded.id, authorize?: false)
      assert first.state == :failed
      assert first.terminal_cause == :stranded

      # The cadence is a minute and the rollout is a whole fleet, so the second
      # pass is not hypothetical. It must be a no-op rather than a second
      # ending: the read excludes what it already closed, and the terminal
      # write is the first one's.
      age!(stranded, 20)

      assert %{failure: 0, discard: 0} =
               AshOban.Test.schedule_and_run_triggers({Run, :stranded})

      second = Ash.get!(Run, stranded.id, authorize?: false)
      assert second.state == first.state
      assert second.terminal_cause == first.terminal_cause
      assert second.terminated_at == first.terminated_at

      # And exactly one terminal event, which is the fact a reader of the
      # transcript sees. Two would say the run ended twice.
      assert 1 ==
               Lagrange.Engine.RunEvent
               |> Ash.Query.filter(run_id == ^stranded.id and kind == :terminal)
               |> Ash.count!(authorize?: false)
    end
  end

  describe "🔒 the sweep gives the slot back with the run (4.4)" do
    @tag subject: "Lagrange.Engine/tenant-s-counter-agrees-runs"
    test "the tenant's counter agrees with the runs still holding slots", ctx do
      cap(ctx, 3)

      swept = claimed_run(ctx)
      survivor = claimed_run(ctx)

      assert swept.holds_tenant_slot?
      assert survivor.holds_tenant_slot?
      assert admission(ctx).active_runs == 2

      {:ok, _ended} = Engine.strand_run(swept, scope: ctx.scope)

      # The invariant `agents` states, not a hard-coded number: the counter the
      # cap is enforced against is what the rows say it is. A sweep that ended
      # a run without giving its slot back leaves a tenant permanently one
      # short, and nothing in the run's own row would say so.
      assert admission(ctx).active_runs == holders(ctx)
      assert holders(ctx) == 1
      refute Ash.get!(Run, swept.id, authorize?: false).holds_tenant_slot?
      assert Ash.get!(Run, survivor.id, authorize?: false).holds_tenant_slot?
    end
  end

  describe "🔒 the reported defect: run 01a08193-4127 (4.6)" do
    @tag subject: "Lagrange.Engine/run-left-cancelled-gate-ends"
    test "a run left at a cancelled gate ends without anyone pressing anything", ctx do
      run =
        ctx
        |> admitted()
        |> Engine.start_run!(%{current_stage: :shout}, scope: ctx.scope)

      stage =
        Engine.begin_stage!(
          %{run_id: run.id, role: :shout, attempt: 1, input: %{"objective" => "plan"}},
          scope: ctx.scope
        )

      Engine.finish_stage!(stage, :ok, %{output: %{}}, scope: ctx.scope)
      {:ok, gate} = Gates.open(stage, :echo_ack, scope: ctx.scope)

      parked = Ash.get!(Run, run.id, authorize?: false)
      assert parked.state == :awaiting_input

      # The shape of the incident, and the whole of it: the gate is gone, so
      # nothing will ever be answered, and the gate's own expiry sweep will
      # never look at it again either -- it only takes OPEN gates. The run's
      # state still says a person is being waited on, and the studio reads
      # that state and reports the agents as working. MEASURED 2026-09-08: run
      # 01a08193-4127-7768-9c6b-ea593358bbeb sat like this for twenty minutes,
      # across reloads.
      Engine.cancel_gate!(gate, %{}, scope: ctx.scope)
      assert Ash.get!(Run, run.id, authorize?: false).state == :awaiting_input

      age!(run, 20)

      assert %{failure: 0, discard: 0} =
               AshOban.Test.schedule_and_run_triggers({Run, :stranded})

      ended = Ash.get!(Run, run.id, authorize?: false)

      assert ended.state in Run.terminal_states(),
             "the run the change is named after is still #{ended.state}"

      # And it says what happened, rather than borrowing a cause that would
      # blame the model or the person.
      assert ended.terminal_cause == :stranded
    end
  end

  # --- helpers ---------------------------------------------------------------

  # `check all` runs its body many times inside one test, and each run needs a
  # tenant of its own only if the rows collide. They do not -- every run here
  # is its own thread -- so the tenant is built once and read out of the test
  # context.
  defp context do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.project(owner_ref: tenant.id, name: "stranded-test")

    %{tenant: tenant, scope: scope, project: project}
  end

  defp held_run(ctx, holders) do
    run =
      ctx
      |> admitted()
      |> Engine.start_run!(%{current_stage: :shout}, scope: ctx.scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, attempt: 1, input: %{"objective" => "plan"}},
        scope: ctx.scope
      )

    if !holders[:stage?] do
      Engine.finish_stage!(stage, :ok, %{output: %{}}, scope: ctx.scope)
    end

    # ⚠️ The sandbox is attached BEFORE the gate is opened. `Gates.open/3`
    # parks the run, so the row in hand is stale afterwards and the attach
    # would be refused for the wrong reason.
    if holders[:sandbox?] do
      Engine.record_run_attachment!(
        run,
        :sandbox,
        %{sandbox_ref: "sandbox-#{run.id}", provisioned?: true},
        scope: ctx.scope
      )
    end

    if holders[:gate?] do
      {:ok, _gate} = Gates.open(stage, :echo_ack, scope: ctx.scope)
    end

    Ash.get!(Run, run.id, authorize?: false)
  end

  defp admitted(ctx) do
    thread =
      Engine.open_thread!(
        ctx.tenant.id,
        ctx.project.id,
        %{title: "stranded-#{System.unique_integer([:positive])}"},
        scope: ctx.scope
      )

    Engine.admit_run!(
      %{
        tenant_id: ctx.tenant.id,
        thread_id: thread.id,
        project_id: ctx.project.id,
        starting_stage: :shout,
        instruction: @instruction,
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      },
      scope: ctx.scope
    )
  end

  # The cutoff defaults to a moment in the future, so every row built by this
  # file is past it and staleness never decides an assertion that is about a
  # holder. The one test that IS about staleness passes its own.
  # Moves a run's last-touched moment into the past, in SQL, because every
  # write Ash makes advances `updated_at` -- there is no action that leaves a
  # run looking untouched, which is the point of the column.
  # A run that actually holds a slot: `start_run` alone does not take one --
  # `Admission.claim/2` is what reserves it, and a test that skipped the claim
  # would assert against a counter no run had ever moved.
  defp claimed_run(ctx) do
    run = admitted(ctx)
    :ok = Lagrange.Engine.Admission.claim(run, scope: ctx.scope)
    Engine.start_run!(run, %{current_stage: :shout}, scope: ctx.scope)
  end

  defp cap(ctx, cap) do
    {:ok, row} = Lagrange.Engine.Admission.open(ctx.tenant.id, scope: ctx.scope)
    Engine.set_concurrent_run_cap!(row, %{concurrent_run_cap: cap}, authorize?: false)
  end

  # `Admission.open/2` rather than a read: the row is created on first use.
  defp admission(ctx) do
    {:ok, row} = Lagrange.Engine.Admission.open(ctx.tenant.id, scope: ctx.scope)
    row
  end

  defp holders(ctx) do
    Run
    |> Ash.Query.filter(tenant_id == ^ctx.tenant.id and holds_tenant_slot? == true)
    |> Ash.count!(authorize?: false)
  end

  defp age!(run, minutes) do
    {:ok, id} = Ecto.UUID.dump(run.id)

    Lagrange.Platform.TestRepo.query!(
      "UPDATE engine_runs SET updated_at = updated_at - make_interval(mins => $2) WHERE id = $1",
      [id, minutes]
    )

    # A transcript row is movement too (see `:stranded`), so a run that has
    # not moved for `minutes` has not written one either.
    Lagrange.Platform.TestRepo.query!(
      "UPDATE engine_run_events SET inserted_at = inserted_at - make_interval(mins => $2) " <>
        "WHERE run_id = $1",
      [id, minutes]
    )
  end

  defp swept?(run, stale_before \\ DateTime.add(DateTime.utc_now(), 1, :minute)) do
    Run
    |> Ash.Query.for_read(:stranded, %{stale_before: stale_before}, authorize?: false)
    |> Ash.read!()
    |> Enum.any?(&(&1.id == run.id))
  end
end
