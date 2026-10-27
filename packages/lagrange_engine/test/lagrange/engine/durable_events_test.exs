defmodule Lagrange.Engine.DurableEventsTest do
  @moduledoc """
  A run's history is durable, ordered, append-only and its own (007 T007, T009,
  T012-T014; `FR-016`, `FR-023`, `FR-024`, `FR-025`).

  ## What this file cannot assert, and where that is asserted instead

  Contiguity of `seq` under real concurrency: the sandbox's one shared
  transaction never contends for the run row's lock, so
  `Lagrange.Engine.EventSeqConcurrencyTest` asserts it over real connections.

  The trace-context pin exists only to keep a measured finding from expiring. A
  finding measured once and then written into a document is a fact about the
  day it was measured; a finding a test asserts is a fact about today.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: unstated -- a run's history is append-only, ordered per run, with one terminal event

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Test.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    other_tenant_id = Ash.UUID.generate()
    project = Generators.Projects.project(owner_ref: tenant_id, name: "events-test")
    scope = tenant_opts(tenant_id)

    thread = Engine.open_thread!(tenant_id, project.id, %{title: "t"}, scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant_id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :shout,
          instruction: "build the thing"
        },
        scope
      )

    {:ok,
     admitted: admitted_seq(run, scope),
     tenant_id: tenant_id,
     other_tenant_id: other_tenant_id,
     project: project,
     thread: thread,
     run: run,
     scope: scope,
     other_scope: [context: %{tenant_id: other_tenant_id}]}
  end

  # Every `.ex` under every umbrella app.
  #
  # ⚠️ MEASURED, and it is the reason this is a function rather than a wildcard
  # written twice.
  #
  # The count guard is the part that matters. Anchoring the path fixes today's
  # bug; asserting the glob found something is what stops the next one.
  defp emit(ctx, kind, payload \\ %{}) do
    Engine.emit_run_event!(%{run_id: ctx.run.id, kind: kind, payload: payload}, ctx.scope)
  end

  # Admission records the run's instruction, so a fresh run's history already holds
  # its `:artifact_recorded`; every seq below counts from where admission left it.
  defp admitted_seq(run, scope) do
    case Engine.get_run_cursor!(run.id, scope) do
      nil -> 0
      cursor -> cursor.last_event_seq
    end
  end

  describe "append-only (T007)" do
    @tag subject: "Lagrange.Engine.RunEvent/resource-has-no-destroy-action"
    test "the resource has no destroy action, and its one update is compaction" do
      names = Enum.map(Ash.Resource.Info.actions(RunEvent), & &1.name)
      types = Enum.map(Ash.Resource.Info.actions(RunEvent), & &1.type) |> Enum.uniq()

      # ⚠️ Asserted over the resource's own action list rather than by calling
      # something and watching it fail. "Calling it fails" is also true of a
      # typo, and would go on being true after someone added another update.
      assert :emit in names
      assert Enum.sort(types) == [:action, :create, :read, :update]

      assert for(a <- Ash.Resource.Info.actions(RunEvent), a.type == :action, do: a.name) ==
               [:tool_result]

      assert [%{name: :compact, accept: []}] =
               for(a <- Ash.Resource.Info.actions(RunEvent), a.type == :update, do: a)

      refute :destroy in types
    end

    @tag subject: "Lagrange.Engine/seq-not-writable-caller"
    test "seq is not writable by a caller", ctx do
      emit_action = Ash.Resource.Info.action(RunEvent, :emit)

      refute :seq in emit_action.accept

      # ⚠️ And supplying it is **refused**, not accepted-and-ignored. The
      # difference is what a caller is told: a silently discarded `seq` lets a
      # caller believe it renumbered a history and get a success back.
      assert {:error, %Ash.Error.Invalid{} = error} =
               Engine.emit_run_event(
                 %{run_id: ctx.run.id, kind: :plan, seq: 99},
                 ctx.scope
               )

      assert Exception.message(error) =~ "No such input `seq`"
    end
  end

  describe "seq (T008)" do
    @tag subject: "Lagrange.Engine/starts-1-increments-per-run"
    test "starts at 1 and increments per run", ctx do
      assert Engine.list_events_for_run!(ctx.run.id, ctx.scope) == []
      assert emit(ctx, :stage_started).seq == 1
      assert emit(ctx, :plan).seq == 2
      assert emit(ctx, :self_check).seq == 3
    end

    @tag subject: "Lagrange.Engine/per-run-not-global"
    test "is per-run, not global", ctx do
      other_run =
        Engine.admit_run!(
          %{
            tenant_id: ctx.tenant_id,
            thread_id: Engine.open_thread!(ctx.tenant_id, ctx.project.id, %{}, ctx.scope).id,
            project_id: ctx.project.id,
            starting_stage: :shout,
            instruction: "build the thing"
          },
          ctx.scope
        )

      other_admitted = admitted_seq(other_run, ctx.scope)

      emit(ctx, :plan)
      emit(ctx, :plan)

      first_of_other =
        Engine.emit_run_event!(%{run_id: other_run.id, kind: :plan}, ctx.scope)

      # A global sequence would count this run's two as well. `FR-025`'s joiner
      # asks "give me everything after 2" of *its own* run, and a shared counter
      # makes that question unanswerable without also knowing what every other
      # run did.
      assert first_of_other.seq == other_admitted + 1
    end

    @tag subject: "Lagrange.Engine/history-reads-back-seq-order"
    test "history reads back in seq order, and after a cursor", ctx do
      emit(ctx, :stage_started)
      emit(ctx, :plan)
      emit(ctx, :self_check)
      emit(ctx, :stage_finished)

      a = ctx.admitted
      all = Engine.list_events_for_run!(ctx.run.id, ctx.scope)
      assert Enum.map(all, & &1.seq) == Enum.to_list(1..(a + 4))

      assert all |> Enum.drop(a) |> Enum.map(& &1.kind) ==
               [:stage_started, :plan, :self_check, :stage_finished]

      # Exclusive, so a subscriber passes the last `seq` it saw.
      after_two = Engine.list_events_for_run_after!(ctx.run.id, a + 2, ctx.scope)
      assert Enum.map(after_two, & &1.seq) == [a + 3, a + 4]
    end
  end

  describe "exactly one terminal per run (T007)" do
    @tag subject: ["Lagrange.Engine/second-terminal-event-refused", "engine/FR-545/S2"]
    test "a second terminal event is refused", ctx do
      assert emit(ctx, :terminal, %{"cause" => "ok"})

      assert {:error, %Ash.Error.Invalid{} = error} =
               Engine.emit_run_event(
                 %{run_id: ctx.run.id, kind: :terminal, payload: %{"cause" => "timeout"}},
                 ctx.scope
               )

      # ⚠️ Asserted as a named refusal, not as "an error happened". The port
      # contract calls exactly-one-terminal a contract term; a caller that
      # cannot tell this from a connection failure cannot honour it.
      assert Exception.message(error) =~ "already emitted its terminal event"
    end

    @tag subject: "Lagrange.Engine/refused-terminal-does-not-consume"
    test "the refused terminal does not consume a seq that a later event needs", ctx do
      emit(ctx, :terminal)

      assert {:error, _} =
               Engine.emit_run_event(%{run_id: ctx.run.id, kind: :terminal}, ctx.scope)

      # ⚠️ The counter itself, first. Without this the test below cannot tell
      # "allocated and rolled back" from "never allocated" -- both leave the
      # next event at 2 -- and only the first is what the implementation does.
      a = ctx.admitted
      assert Engine.get_run_cursor!(ctx.run.id, ctx.scope).last_event_seq == a + 1

      # ⚠️ The allocation happens *before* the insert that gets refused, so
      # this is the assertion that the allocation rolls back with it. Without a
      # transaction around the two, the run's history would skip a seq -- and a
      # `FR-025` joiner cannot distinguish a permanent gap from an event still in
      # flight.
      next = emit(ctx, :gate_opened)
      assert next.seq == a + 2

      assert Enum.map(Engine.list_events_for_run!(ctx.run.id, ctx.scope), & &1.seq) ==
               Enum.to_list(1..(a + 2))
    end
  end

  describe "isolation" do
    @tag subject: "Lagrange.Engine/another-tenant-cannot-read-run"
    test "another tenant cannot read a run's events", ctx do
      emit(ctx, :plan)

      assert Engine.list_events_for_run!(ctx.run.id, ctx.other_scope) == []
    end

    @tag subject: "Lagrange.Engine/another-tenant-cannot-emit-against"
    test "another tenant cannot emit against this run", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               Engine.emit_run_event(
                 %{run_id: ctx.run.id, kind: :plan},
                 ctx.other_scope
               )

      # ⚠️ And the refusal happened before the counter moved. A policy that
      # refused only the insert would leave the run's cursor advanced by a
      # caller with no right to the run -- a gap in a tenant's history that
      # another tenant caused.
      assert admitted_seq(ctx.run, ctx.scope) == ctx.admitted
    end
  end

  describe "append and live fan-out are one action (T009)" do
    @tag subject: "Lagrange.Engine/emitting-both-persists-row-broadcasts"
    test "emitting both persists the row and broadcasts it", ctx do
      {:ok, subscription} = Events.subscribe(ctx.run)
      on_exit(fn -> Events.unsubscribe(subscription) end)

      event = emit(ctx, :plan, %{"steps" => ["a"]})

      assert_receive {:run_event, data}, 5_000
      assert data.run_id == ctx.run.id
      assert data.kind == :plan
      assert data.seq == event.seq
      assert data.payload == %{"steps" => ["a"]}

      # The recorded half, from PostgreSQL rather than from the broadcast. Both
      # halves asserted, because a test that checked only the broadcast is exactly
      # how a streamed-but-not-recorded run reads green.
      assert [persisted] = Engine.list_events_for_run_after!(ctx.run.id, ctx.admitted, ctx.scope)
      assert persisted.id == event.id
      assert persisted.payload == %{"steps" => ["a"]}
    end

    @tag subject: "Lagrange.Engine/subscriber-one-run-receives-nothing"
    test "a subscriber to one run receives nothing of another's", ctx do
      other_run =
        Engine.admit_run!(
          %{
            tenant_id: ctx.tenant_id,
            thread_id: Engine.open_thread!(ctx.tenant_id, ctx.project.id, %{}, ctx.scope).id,
            project_id: ctx.project.id,
            starting_stage: :shout,
            instruction: "build the thing"
          },
          ctx.scope
        )

      other_admitted = admitted_seq(other_run, ctx.scope)

      {:ok, subscription} = Events.subscribe(ctx.run)
      on_exit(fn -> Events.unsubscribe(subscription) end)

      other_event = Engine.emit_run_event!(%{run_id: other_run.id, kind: :plan}, ctx.scope)
      emit(ctx, :self_check)

      # ⚠️ The other run really did emit. Without this the `refute_receive`
      # below passes just as well against an emit that never happened, which
      # is the cheapest way for an isolation test to be vacuous.
      assert [persisted] =
               Engine.list_events_for_run_after!(other_run.id, other_admitted, ctx.scope)

      assert persisted.id == other_event.id

      # Ordered so the *wanted* event is published second: if the unwanted one
      # were delivered it would arrive first, and asserting on the wanted one
      # alone would still pass. The refute is what carries the claim.
      assert_receive {:run_event, data}, 5_000
      assert {data.run_id, data.kind} == {ctx.run.id, :self_check}
      refute_receive {:run_event, _}, 100
    end
  end

  describe "pin research R11 -- trace context does not cross a process (T014)" do
    @tag subject: "Lagrange.Engine.Run/spawned-worker-derives-tenant-run"
    test "a spawned worker derives the tenant from the run, not from ambient state", ctx do
      OpenTelemetry.Ctx.set_value(:parent_trace, "parent-trace")
      assert OpenTelemetry.Ctx.get_value(:parent_trace, nil) == "parent-trace"

      parent = self()
      run_id = ctx.run.id
      repo_owner = self()

      task =
        Task.async(fn ->
          Ecto.Adapters.SQL.Sandbox.allow(Lagrange.Platform.TestRepo, repo_owner, self())

          # Clear everything ambient, which is what a resumed stage actually
          # gets: a fresh Oban job process, or an agent restarted on another
          # node. `OpenTelemetry.Ctx` is the process dictionary and nothing more.
          Enum.each(Process.get_keys(), &Process.delete/1)

          run = Ash.get!(Lagrange.Engine.Run, run_id, authorize?: false)

          send(parent, :cleared)
          {OpenTelemetry.Ctx.get_value(:parent_trace, nil), run.tenant_id, run.scope_snapshot}
        end)

      assert_receive :cleared, 5_000
      {trace, tenant_id, _snapshot} = Task.await(task)

      # ⚠️ OpenTelemetry's context does not survive `Task.async` or `spawn`
      # unless `Lagrange.Tracing` carries it across. Asserted rather than trusted: if a future version starts
      # propagating it, a tenant riding the process dictionary would begin to
      # *work* -- and the pattern would spread before the next process hop that
      # does not propagate it fails in production.
      refute trace

      # The tenant, meanwhile, came off the record and is correct.
      assert tenant_id == ctx.tenant_id
    end

    @tag subject: "Lagrange.Engine/run-carries-tenant-snapshot-resumed"
    test "the run carries the tenant snapshot a resumed stage reads back", ctx do
      run =
        Engine.admit_run!(
          %{
            tenant_id: ctx.tenant_id,
            thread_id: Engine.open_thread!(ctx.tenant_id, ctx.project.id, %{}, ctx.scope).id,
            project_id: ctx.project.id,
            starting_stage: :shout,
            instruction: "build the thing",
            scope_snapshot: %{"tenant_id" => ctx.tenant_id}
          },
          ctx.scope
        )

      assert Engine.get_run!(run.id, ctx.scope).scope_snapshot == %{
               "tenant_id" => ctx.tenant_id
             }
    end
  end
end
