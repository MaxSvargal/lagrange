defmodule Lagrange.Engine.DeferredFanOutTest do
  @moduledoc """
  `Lagrange.Engine.Events.transact/2` announces a run's events **after** the
  commit, and announces nothing at all when the transaction rolls back.

  ## Why this file is not part of `Lagrange.Engine.DurableEventsTest`

  That module is about one action: an event is appended and fanned out as one
  unit. This one is about the boundary an action runs *inside*, which is the
  half that was wrong. A product's selection settles a gate,
  selects a variant and opens the next gate as one transaction, and every
  announcement in the system is an `after_transaction` hook named for the
  action's transaction rather than for that outer one -- so the hook fired
  first and the commit came second.

  MEASURED 2026-09-08 from a Studio session: `:gate_decided` reached the bus
  while the gate row was still uncommitted. A second tab, refreshing on its own
  connection, read the gate `:open` and redrew the question that had just been
  answered.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: b64124aad, a decision is announced on the bus before its transaction commits

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Test.Generators

  # How long a committed event may take to cross the bus. The claims here are
  # about order -- announced, or not before the commit -- never about speed,
  # and an event that arrives returns the assert at once, so the bound only
  # has to outlast a loaded machine.
  @delivered 5_000

  setup do
    tenant_id = Ash.UUID.generate()
    project = Generators.Projects.project(owner_ref: tenant_id, name: "deferred-fan-out")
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

    {:ok, subscription} = Events.subscribe(run)
    on_exit(fn -> Events.unsubscribe(subscription) end)

    {:ok,
     tenant_id: tenant_id,
     project: project,
     thread: thread,
     run: run,
     scope: scope,
     admitted: Engine.list_events_for_run!(run.id, scope)}
  end

  describe "the announcement waits for the commit" do
    @tag subject: "Lagrange.Engine/event-emitted-inside-boundary-reaches"
    test "an event emitted inside the boundary reaches the bus only after it", ctx do
      result =
        Events.transact(RunEvent, fn ->
          event = emit(ctx, :plan, %{"steps" => ["a"]})

          # ⚠️ The assertion is *inside* the boundary, because outside it the
          # ordering is unobservable: an event published early and an event
          # published on commit both arrive before the next line of a test.
          refute_receive {:run_event, _}, 200

          event
        end)

      assert {:ok, event} = result
      assert_receive {:run_event, data}, @delivered
      assert {data.run_id, data.kind} == {ctx.run.id, :plan}
      assert data.seq == event.seq
    end

    @tag subject: "Lagrange.Engine/rolled-back-boundary-announces-nothing"
    test "a rolled back boundary announces nothing", ctx do
      assert {:error, :nope} =
               Events.transact(RunEvent, fn ->
                 emit(ctx, :plan, %{"steps" => ["a"]})
                 {:error, :nope}
               end)

      refute_receive {:run_event, _}, 200

      # And the row is gone with it, so the silence is honest rather than a
      # committed event nobody was told about.
      assert Engine.list_events_for_run!(ctx.run.id, ctx.scope) == ctx.admitted
    end

    @tag subject: "Lagrange.Engine/nested-boundary-leaves-flush-outer"
    test "a nested boundary leaves the flush to the outer one", ctx do
      assert {:ok, :done} =
               Events.transact(RunEvent, fn ->
                 assert {:ok, :inner} =
                          Events.transact(RunEvent, fn ->
                            emit(ctx, :plan, %{"steps" => ["a"]})
                            :inner
                          end)

                 refute_receive {:run_event, _}, 200
                 :done
               end)

      assert_receive {:run_event, _}, @delivered
    end

    @tag subject: "Lagrange.Engine/events-go-out-order-they"
    test "events go out in the order they were emitted", ctx do
      assert {:ok, :done} =
               Events.transact(RunEvent, fn ->
                 emit(ctx, :plan, %{"n" => 1})
                 emit(ctx, :self_check, %{"n" => 2})
                 :done
               end)

      assert_receive {:run_event, first}, @delivered
      assert_receive {:run_event, second}, @delivered
      assert first.kind == :plan
      assert second.kind == :self_check
      assert first.seq < second.seq
    end
  end

  describe "the caller's error survives the rollback" do
    @tag subject: "Lagrange.Engine.Events/reason-tuple-comes-back-shape"
    test "a reason tuple comes back the shape it went in", ctx do
      reason = {:gate_not_open, ctx.run.id, :decided}

      # ⚠️ Every product caller that settles a gate matches on the tuple.
      #
      # `Ash.transact/3` hands its rollback reason through
      # `Ash.Error.to_ash_error/1`; the stash in `Events.transact/2` keeps it
      # from becoming an `%Ash.Error.Unknown{}`.
      assert {:error, ^reason} = Events.transact(RunEvent, fn -> {:error, reason} end)
    end

    @tag subject: "Lagrange.Engine.Events/raise-still-propagates-raise"
    test "a raise still propagates as a raise" do
      assert_raise RuntimeError, "boom", fn ->
        Events.transact(RunEvent, fn -> raise "boom" end)
      end
    end
  end

  describe "outside a boundary nothing changes" do
    @tag subject: "Lagrange.Engine/event-emitted-own-announced-immediately"
    test "an event emitted on its own is announced immediately", ctx do
      event = emit(ctx, :plan, %{"steps" => ["a"]})

      assert_receive {:run_event, data}, @delivered
      assert data.id == event.id
    end
  end

  defp emit(ctx, kind, payload) do
    Engine.emit_run_event!(%{run_id: ctx.run.id, kind: kind, payload: payload}, ctx.scope)
  end
end
