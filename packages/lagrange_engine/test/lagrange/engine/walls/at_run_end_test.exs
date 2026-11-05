defmodule Lagrange.Engine.Walls.AtRunEndTest do
  @moduledoc """
  `Lagrange.Engine.Events.after_commit/1`, and the walls a run's ending records
  through its `:record_terminal_wall` effect (`agents/FR-291`, `platform/FR-021`).
  """
  use Lagrange.Engine.Test.DataCase, async: true

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Events
  alias Lagrange.Resource.Effects.Testing
  alias Lagrange.Engine.Test.Generators

  describe "Events.after_commit/1" do
    @tag subject: "Lagrange.Engine.Events/callback-queued-nested-transact-runs"
    test "a callback queued in a nested transact runs once, after the outer commit" do
      me = self()

      assert {:ok, :done} =
               Events.transact(Run, fn ->
                 {:ok, _} =
                   Events.transact(Run, fn ->
                     Events.after_commit(fn -> send(me, :ran) end)
                     :inner
                   end)

                 refute_received :ran, "the callback ran at the inner boundary"
                 :done
               end)

      assert_received :ran
      refute_received :ran
    end

    @tag subject: "Lagrange.Engine.Events/callback-queued-transact-rolls-back"
    test "a callback queued in a transact that rolls back never runs" do
      me = self()

      assert {:error, :undone} =
               Events.transact(Run, fn ->
                 {:ok, _} =
                   Events.transact(Run, fn ->
                     Events.after_commit(fn -> send(me, :ran) end)
                     :inner
                   end)

                 {:error, :undone}
               end)

      refute_received :ran, "a rolled-back transaction ran its after-commit callback"
    end

    @tag subject: "Lagrange.Engine.Events/outside-transact-runs-now-raise"
    test "outside a transact it runs now, and a raise does not reach the caller" do
      me = self()
      assert :ok = Events.after_commit(fn -> send(me, :ran) end)
      assert_received :ran

      ExUnit.CaptureLog.capture_log(fn ->
        assert :ok = Events.after_commit(fn -> raise "boom" end)
      end)
    end
  end

  describe "a run's ending maps its cause to a wall" do
    @describetag given: [:tenant, :scope]
    setup %{scope: scope, tenant: tenant} do
      project = Generators.project(owner_ref: tenant.id, name: "walls")
      thread = Engine.open_thread!(tenant.id, project.id, %{title: "walls"}, scope: scope)

      run =
        Engine.admit_run!(
          %{
            tenant_id: tenant.id,
            thread_id: thread.id,
            project_id: project.id,
            route: :echo,
            starting_stage: :say,
            instruction: "build",
            environment_id: Ash.UUID.generate()
          },
          scope: scope
        )

      run = Engine.start_run!(run, %{}, scope: scope)
      {:ok, run: run, scope: scope, admin: Generators.Accounts.platform_admin()}
    end

    defp codes(ctx), do: ctx |> walls() |> Enum.map(& &1.code)

    defp walls(ctx) do
      Testing.run_effects()
      Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
    end

    for {cause, code} <- [
          verification_exhausted: :verification_exhausted,
          continuations_exhausted: :continuations_exhausted,
          timeout: :stage_timed_out,
          stage_ceiling: :stage_timed_out
        ] do
      @tag subject: "Lagrange.Engine/run-failed-#{cause}-records-#{code}"
      test "a run failed on #{cause} records #{code}", ctx do
        Engine.fail_run!(ctx.run, unquote(cause), scope: ctx.scope)
        assert codes(ctx) == [unquote(code)]
      end
    end

    @tag subject: "Lagrange.Engine/failure-s-detail-reaches-terminal"
    test "the failure's detail reaches its terminal event and its wall", ctx do
      failures = [%{"step" => "test", "output" => "1 test, 1 failure"}]

      Engine.fail_run!(ctx.run, :verification_exhausted, %{detail: %{failures: failures}},
        scope: ctx.scope
      )

      [wall] = walls(ctx)
      assert wall.detail["failures"] == failures

      [event] =
        Lagrange.Engine.RunEvent
        |> Ash.Query.filter(run_id == ^ctx.run.id and kind == :terminal)
        |> Ash.read!(authorize?: false)

      assert event.payload["detail"]["failures"] == failures
    end

    @tag subject: "Lagrange.Engine/run-cancelled-person-records-stopped"
    test "a run cancelled by the person records stopped_by_person", ctx do
      Engine.cancel_run!(ctx.run, :cancelled_by_user, scope: ctx.scope)
      assert codes(ctx) == [:stopped_by_person]
    end

    @tag subject: "Lagrange.Engine/run-whose-decision-expired-records"
    test "a run whose decision expired records decision_expired", ctx do
      parked = Engine.park_run!(ctx.run, %{}, scope: ctx.scope)
      Engine.expire_run!(parked, scope: ctx.scope)
      assert codes(ctx) == [:decision_expired]
    end

    @tag subject: "Lagrange.Engine/run-finished-failed-another-cause"
    test "a run that finished, or failed on another cause, records nothing", ctx do
      Engine.complete_run!(ctx.run, %{}, scope: ctx.scope)
      assert codes(ctx) == []
    end

    @tag subject: "Lagrange.Engine/ending-inside-transact-rolls-back"
    test "an ending inside a transact that rolls back records nothing", ctx do
      assert {:error, :undone} =
               Events.transact(Run, fn ->
                 Engine.fail_run!(ctx.run, :verification_exhausted, scope: ctx.scope)
                 {:error, :undone}
               end)

      Testing.refute_effect(:record_terminal_wall, key: ctx.run.id, tenant: ctx.run.tenant_id)
      assert codes(ctx) == []
    end

    @tag subject: "Lagrange.Engine/rerun-admitted-transact-rolls-back"
    test "a rerun admitted in a transact that rolls back records no effect", ctx do
      Engine.fail_run!(ctx.run, :execution_failed, scope: ctx.scope)
      me = self()

      assert {:error, :undone} =
               Events.transact(Run, fn ->
                 again =
                   Engine.admit_run!(
                     %{
                       tenant_id: ctx.run.tenant_id,
                       thread_id: ctx.run.thread_id,
                       project_id: ctx.run.project_id,
                       route: :echo,
                       starting_stage: :say,
                       instruction: "again",
                       environment_id: Ash.UUID.generate()
                     },
                     scope: ctx.scope
                   )

                 Testing.assert_effect(:record_rerun, key: again.id, tenant: again.tenant_id)
                 send(me, {:again, again.id})
                 {:error, :undone}
               end)

      assert_received {:again, again_id}
      Testing.refute_effect(:record_rerun, key: again_id, tenant: ctx.run.tenant_id)
    end
  end
end
