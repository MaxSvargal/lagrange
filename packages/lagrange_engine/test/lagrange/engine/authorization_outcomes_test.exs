defmodule Lagrange.Engine.AuthorizationOutcomesTest do
  @moduledoc """
  What `Lagrange.Engine` authorizes, identical with and without the
  tenant-isolation declaration (`extensions: [Lagrange.Resource]`) on its resources.

  * **Structural.** Every policy on every engine resource, as
    `Lagrange.Engine.Test.PolicySnapshot.snapshot/1` renders it.
  * **Behavioural.** Real reads and a real create across a real tenant boundary.

  `Run` and `Thread` isolate on their own `tenant_id`; `Stage`, `RunEvent` and
  `Gate` isolate through `run.tenant_id`. `TenantAdmission` is checked structurally only.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: unstated -- declaring tenant isolation on an agents resource moves no auth outcome

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.TenantAdmission
  alias Lagrange.Engine.Thread
  alias Lagrange.Engine.Test.PolicySnapshot
  alias Lagrange.Engine.Test.Generators

  # The policy every one of these resources opens with. Named once here because
  # naming it six times below would hide which resource actually differs.
  @platform_admin_bypass %{
    condition: ["actor.platform_admin? == true"],
    checks: [authorize_if: "always true"]
  }

  # Second, from the same extension.
  @operator_bypass %{
    condition: ["actor is an enabled operator"],
    checks: [authorize_if: "always true"]
  }

  @oban_bypass %{
    condition: ["AshOban is performing this interaction"],
    checks: [authorize_if: "always true"]
  }

  @direct_isolation "tenant_id == {:_context, :tenant_id}"
  @transitive_isolation "run.tenant_id == {:_context, :tenant_id}"

  describe "the policy set each resource had before the declaration (4.1)" do
    @tag subject: "Lagrange.Engine.Thread/policy-set"
    test "Thread" do
      assert PolicySnapshot.snapshot(Thread) == [
               @platform_admin_bypass,
               @operator_bypass,
               %{
                 condition: ["action.type == :read"],
                 checks: [authorize_if: @direct_isolation]
               },
               %{
                 condition: ["action.type == :create"],
                 checks: [authorize_if: "the scope's tenant owns the target project"]
               },
               %{
                 condition: ["action.type in [:update, :destroy]"],
                 checks: [authorize_if: @direct_isolation]
               }
             ]
    end

    @tag subject: "Lagrange.Engine.Run/policy-set"
    test "Run" do
      assert PolicySnapshot.snapshot(Run) == [
               @platform_admin_bypass,
               @operator_bypass,
               @oban_bypass,
               # A house run has no thread and is the operators' alone; a flow run
               # has none either and is its tenant's.
               %{
                 condition: ["action.type == :read"],
                 checks: [
                   forbid_if: "is_nil(thread_id) and (origin != :flow)",
                   authorize_if: @direct_isolation
                 ]
               },
               %{
                 condition: ["action.type == :create"],
                 checks: [
                   authorize_if: "action == :admit_house",
                   authorize_if: "a flow run admitted in the scope's own tenant",
                   authorize_if: "the scope's tenant owns the target thread"
                 ]
               },
               # The platform's performance figures are the
               # operators' alone, reached through the bypasses above.
               %{condition: ["action == :performance"], checks: [forbid_if: "always true"]},
               # An API token narrows what its scope may do (`api/FR-002`).
               %{
                 condition: ["action.type == :read"],
                 checks: [authorize_if: "the scope's API grants include runs:read"]
               },
               %{
                 condition: ["action == :request"],
                 checks: [authorize_if: "the scope's API grants include runs:write"]
               },
               # Undoing what a run whose person left kept done (`engine/FR-571`).
               %{
                 condition: ["action == :compensate"],
                 checks: [authorize_if: "the scope's API grants include runs:write"]
               },
               %{
                 condition: ["action.type in [:update, :destroy]"],
                 checks: [authorize_if: @direct_isolation]
               }
             ]
    end

    @tag subject: "Lagrange.Engine.TenantAdmission/policy-set"
    test "TenantAdmission" do
      assert PolicySnapshot.snapshot(TenantAdmission) == [
               @platform_admin_bypass,
               @operator_bypass,
               %{
                 condition: ["action.type == :read"],
                 checks: [authorize_if: @direct_isolation]
               },
               %{
                 condition: ["action == :open"],
                 checks: [authorize_if: @direct_isolation]
               },
               %{
                 condition: ["action in [:reserve, :release_slot, :occupy]"],
                 checks: [authorize_if: @direct_isolation]
               },
               %{
                 condition: ["action in [:set_cap, :reconcile, :converge]"],
                 checks: [
                   forbid_unless: "actor.platform_admin? == true",
                   authorize_if: "always true"
                 ]
               }
             ]
    end

    @tag subject: "Lagrange.Engine.RunEvent/policy-set"
    test "RunEvent" do
      assert PolicySnapshot.snapshot(RunEvent) == [
               @platform_admin_bypass,
               @operator_bypass,
               %{
                 condition: ["action.type == :read"],
                 checks: [authorize_if: @direct_isolation]
               },
               %{
                 condition: ["action.type == :create"],
                 checks: [authorize_if: "the scope's tenant owns the target run"]
               },
               %{condition: ["action == :tool_result"], checks: [authorize_if: "always true"]}
             ]
    end

    @tag subject: "Lagrange.Engine.Stage/policy-set"
    test "Stage" do
      assert PolicySnapshot.snapshot(Stage) == [
               @platform_admin_bypass,
               @operator_bypass,
               %{
                 condition: ["action.type == :read"],
                 checks: [authorize_if: @transitive_isolation]
               },
               %{
                 condition: ["action.type == :create"],
                 checks: [authorize_if: "the scope's tenant owns the target run"]
               },
               # The platform's performance figures are the
               # operators' alone, reached through the bypasses above.
               %{
                 condition: ["action in [:role_performance, :stage_performance]"],
                 checks: [forbid_if: "always true"]
               },
               %{
                 condition: ["action.type in [:update, :destroy]"],
                 checks: [authorize_if: @transitive_isolation]
               }
             ]
    end

    @tag subject: "Lagrange.Engine.Gate/policy-set"
    test "Gate" do
      assert PolicySnapshot.snapshot(Gate) == [
               @platform_admin_bypass,
               @operator_bypass,
               @oban_bypass,
               %{
                 condition: ["action.type == :read"],
                 checks: [authorize_if: @transitive_isolation]
               },
               %{
                 condition: ["action.type == :create"],
                 checks: [authorize_if: "the scope's tenant owns the target run"]
               },
               %{
                 condition: ["action.type in [:update, :destroy]"],
                 checks: [authorize_if: @transitive_isolation]
               },
               %{
                 condition: ["action == :answer"],
                 checks: [authorize_if: "the scope's API grants include gates:write"]
               }
             ]
    end

    @tag subject: "Lagrange.Engine/every-resource-authorizes-through-policies"
    test "every one of them still authorizes through Ash.Policy.Authorizer" do
      # A resource that loses its authorizer authorizes everything, and its
      # policy snapshot goes empty rather than wrong -- so the snapshots above
      # would still pass while nothing was enforced. This is the assertion that
      # closes that hole.
      for resource <- [Thread, Run, TenantAdmission, RunEvent, Stage, Gate] do
        assert PolicySnapshot.authorizers(resource) == [Ash.Policy.Authorizer],
               "#{inspect(resource)} no longer authorizes through Ash.Policy.Authorizer"
      end
    end
  end

  describe "the outcomes those policies produce against a database (4.1)" do
    setup do
      tenant_id = Ash.UUID.generate()
      other_tenant_id = Ash.UUID.generate()
      scope = tenant_opts(tenant_id)
      other_scope = tenant_opts(other_tenant_id)

      project = Generators.project(owner_ref: tenant_id, name: "outcomes")
      thread = Engine.open_thread!(tenant_id, project.id, %{title: "outcomes"}, scope)

      run =
        Engine.admit_run!(
          %{
            tenant_id: tenant_id,
            thread_id: thread.id,
            project_id: project.id,
            route: :echo,
            instruction: "check the outcomes"
          },
          scope
        )

      stage =
        Engine.begin_stage!(
          %{
            run_id: run.id,
            role: :shout,
            attempt: 1,
            input: %{}
          },
          scope
        )

      {:ok,
       tenant_id: tenant_id,
       other_tenant_id: other_tenant_id,
       scope: scope,
       other_scope: other_scope,
       project: project,
       thread: thread,
       run: run,
       stage: stage}
    end

    @tag subject: "Lagrange.Engine.Run/owning-tenant-reads-own-rows"
    test "the owning tenant reads its own rows", ctx do
      assert ctx.thread.id in ids(Thread, ctx.scope)
      assert ctx.run.id in ids(Run, ctx.scope)
      assert ctx.stage.id in ids(Stage, ctx.scope)
    end

    @tag subject: "Lagrange.Engine.Run/another-tenant-reads-none-them"
    test "another tenant reads none of them", ctx do
      # The cross-tenant read the Isolation Review requires be attempted, on
      # both spellings: `Thread` and `Run` isolate on their own
      # `tenant_id`, `Stage` on its run's.
      refute ctx.thread.id in ids(Thread, ctx.other_scope)
      refute ctx.run.id in ids(Run, ctx.other_scope)
      refute ctx.stage.id in ids(Stage, ctx.other_scope)
    end

    @tag subject: "Lagrange.Engine/run-s-events-visible-owner"
    test "a run's events are visible to the owner and to nobody else", ctx do
      # ⚠️ Admission writes no `RunEvent`: emit one first, or `== []` on both
      # sides passes while measuring nothing.
      event = Engine.emit_run_event!(%{run_id: ctx.run.id, kind: :plan}, ctx.scope)

      assert event.id in ids(RunEvent, ctx.scope)
      assert ids(RunEvent, ctx.other_scope) == []
    end

    @tag subject: "Lagrange.Engine/another-tenant-cannot-emit-event"
    test "another tenant cannot emit an event onto this tenant's run", ctx do
      assert {:error, error} =
               Engine.emit_run_event(%{run_id: ctx.run.id, kind: :plan}, ctx.other_scope)

      assert %Ash.Error.Forbidden{} = error
    end

    @tag subject: "Lagrange.Engine/another-tenant-cannot-open-thread"
    test "another tenant cannot open a thread on this tenant's project", ctx do
      assert {:error, error} =
               Engine.open_thread(
                 ctx.other_tenant_id,
                 ctx.project.id,
                 %{title: "not yours"},
                 ctx.other_scope
               )

      assert %Ash.Error.Forbidden{} = error
    end

    @tag subject: "Lagrange.Engine/another-tenant-cannot-admit-run"
    test "another tenant cannot admit a run onto this tenant's thread", ctx do
      assert {:error, error} =
               Engine.admit_run(
                 %{
                   tenant_id: ctx.other_tenant_id,
                   thread_id: ctx.thread.id,
                   project_id: ctx.project.id,
                   route: :echo,
                   instruction: "not yours"
                 },
                 ctx.other_scope
               )

      assert %Ash.Error.Forbidden{} = error
    end
  end

  defp ids(resource, scope) do
    resource |> Ash.read!(scope) |> Enum.map(& &1.id)
  end
end
