defmodule Lagrange.Engine.LatestEventOfKindTest do
  @moduledoc """
  `RunEvent.:latest_for_run_of_kind`, and the two announcement hooks that were
  asking this question twice and getting different answers to it
  (`openspec/changes/run-event-latest-of-kind`).

  ## Every assertion here names a row

  ⚠️ The action's whole content is `sort: [seq: :desc]` in front of
  `limit: 1`. A test that asserted *some* row came back would pass with the
  sort deleted, which is the defect this change exists to remove -- so each
  test below says **which** `seq` it expects, and each one fails if the sort or
  the filter is dropped.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: a06fe39c8, two announcement hooks read the newest event of a kind differently

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Test.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    project = Generators.Projects.project(owner_ref: tenant_id, name: "latest-of-kind")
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

    {:ok, tenant_id: tenant_id, project: project, thread: thread, run: run, scope: scope}
  end

  defp emit(ctx, kind, payload \\ %{}) do
    Engine.emit_run_event!(%{run_id: ctx.run.id, kind: kind, payload: payload}, ctx.scope)
  end

  # ⚠️ The interface is `get?: true`, so *no such event* comes back as
  # `{:error, Ash.Error.Invalid}` carrying a `NotFound` -- and a **refused
  # argument** comes back as `{:error, Ash.Error.Invalid}` too. Asserting on
  # the outer class alone would let a rejected kind pass as an empty result,
  # which is precisely the confusion the constraint exists to prevent, so every
  # test below reads the inner error instead.
  defp classify({:ok, %Lagrange.Engine.RunEvent{} = event}), do: {:found, event}

  defp classify({:error, %Ash.Error.Invalid{errors: errors}}) do
    case errors do
      [%Ash.Error.Query.NotFound{} | _] -> :none
      [other | _] -> {:refused, other}
    end
  end

  describe "the argument is constrained to the kinds that exist" do
    @tag subject: "Lagrange.Engine/unknown-kind-refused-rather-than"
    test "an unknown kind is refused rather than answered with nothing", ctx do
      # ⚠️ This is the point of constraining the argument. An unconstrained
      # atom would let `:termnal` through, return no rows, and every caller in
      # this repository reads no rows as *that event has not happened yet* --
      # so a typo would be indistinguishable from an unfinished run.
      assert {:refused, refusal} =
               classify(Engine.latest_event_for_run_of_kind(ctx.run.id, :termnal, ctx.scope))

      # Not `:none`. A refusal and an empty result must not arrive as the same
      # thing, or the constraint has bought nothing.
      assert %Ash.Error.Query.InvalidArgument{field: :kind} = refusal
    end

    @tag subject: "Lagrange.Engine/every-kind-resource-declares-accepted"
    test "every kind the resource declares is accepted", ctx do
      for kind <- Lagrange.Engine.RunEvent.kinds() do
        refute match?(
                 {:refused, _},
                 classify(Engine.latest_event_for_run_of_kind(ctx.run.id, kind, ctx.scope))
               ),
               "#{inspect(kind)} is a declared kind and the action refused it"
      end
    end
  end

  describe "which row comes back" do
    @tag subject: "Lagrange.Engine/newest-kind-not-newest-event"
    test "the newest of that kind, not the newest event", ctx do
      first = emit(ctx, :model_output, %{"text" => "one"})
      _other_kind = emit(ctx, :plan, %{"steps" => []})
      newest = emit(ctx, :model_output, %{"text" => "two"})

      assert first.seq < newest.seq

      assert {:found, found} =
               classify(Engine.latest_event_for_run_of_kind(ctx.run.id, :model_output, ctx.scope))

      # Named by `seq`, so deleting `sort: [seq: :desc]` fails this rather than
      # leaving it to PostgreSQL's row order to pass it by accident.
      assert found.seq == newest.seq
      assert found.id == newest.id
      assert found.payload == %{"text" => "two"}
    end

    @tag subject: "Lagrange.Engine/nothing-when-run-has-no"
    test "nothing, when the run has no event of that kind", ctx do
      emit(ctx, :plan)

      assert classify(Engine.latest_event_for_run_of_kind(ctx.run.id, :model_output, ctx.scope)) ==
               :none
    end

    @tag subject: "Lagrange.Engine/asking-run-s-row-never"
    test "the asking run's row, never another run's", ctx do
      other_run =
        Engine.admit_run!(
          %{
            tenant_id: ctx.tenant_id,
            thread_id: Engine.open_thread!(ctx.tenant_id, ctx.project.id, %{}, ctx.scope).id,
            project_id: ctx.project.id,
            starting_stage: :shout,
            instruction: "another"
          },
          ctx.scope
        )

      mine = emit(ctx, :model_output, %{"text" => "mine"})

      later =
        Engine.emit_run_event!(
          %{run_id: other_run.id, kind: :model_output, payload: %{"text" => "theirs"}},
          ctx.scope
        )

      # `seq` is per-run, so both are 1 and a broken filter would be invisible
      # if the assertion were on `seq` alone. Asserted on the id and on the
      # payload, which differ.
      assert mine.seq == later.seq

      assert {:found, found} =
               classify(Engine.latest_event_for_run_of_kind(ctx.run.id, :model_output, ctx.scope))

      assert found.id == mine.id
      assert found.payload == %{"text" => "mine"}
    end
  end

  describe "the announcement hooks read through it" do
    @tag subject: "Lagrange.Engine/second-gate-run-announces-newer"
    test "a second gate on a run announces the newer gate_opened event", ctx do
      {:ok, subscription} = Events.subscribe(ctx.run)
      on_exit(fn -> Events.unsubscribe(subscription) end)

      # Two `:gate_opened` rows on one run is the shape that made the shared
      # sort worth having: unlike `:terminal`, nothing forbids a run from
      # opening a second gate.
      first = emit(ctx, :gate_opened, %{"which" => "first"})
      assert_receive {:run_event, _}, 5_000

      newest = emit(ctx, :gate_opened, %{"which" => "second"})
      assert_receive {:run_event, data}, 5_000

      assert first.seq < newest.seq
      assert data.seq == newest.seq

      assert {:found, found} =
               classify(Engine.latest_event_for_run_of_kind(ctx.run.id, :gate_opened, ctx.scope))

      assert found.id == newest.id
    end

    @tag subject: "Lagrange.Engine/run-holds-most-one-terminal"
    test "a run holds at most one terminal event, and the action finds it", ctx do
      _noise = emit(ctx, :plan)
      terminal = emit(ctx, :terminal, %{"outcome" => "done"})

      # ⚠️ SCR-002. The change's proposal argued the terminal read needed a sort
      # because a run can carry more than one terminal event.
      assert {:error, %Ash.Error.Invalid{} = error} =
               Engine.emit_run_event(
                 %{run_id: ctx.run.id, kind: :terminal, payload: %{"outcome" => "again"}},
                 ctx.scope
               )

      assert Exception.message(error) =~ "already emitted its terminal event"

      assert {:found, found} =
               classify(Engine.latest_event_for_run_of_kind(ctx.run.id, :terminal, ctx.scope))

      assert found.id == terminal.id
    end
  end
end
