defmodule Lagrange.Engine.StageContinuationCountTest do
  @moduledoc """
  The two counters a stage carries, and why they are two (`agents/FR-091`).

  ## What this file is pinning

  Not "a column exists". The fault this change answers is a stage that ran out
  of the harness's room being reported as the role failing -- and the tempting
  repair is to re-dispatch it as another `attempt`. That repair spends the
  Coder<->Verifier retry budget on work that is succeeding, so the requirement
  is explicit that a continuation is the SAME attempt.

  A column is what makes that claim checkable: `:continue` moves one counter and
  is asserted to leave the other alone. The dispatcher that calls it is graded
  separately (`contract/stage_continuation_test.exs`); this file pins the write.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Engine
  alias Lagrange.Engine.{Pipeline, RunWorkspace, StageExecution, Workspace}
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "continuations")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "continuations"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "build a thing",
          environment_id: Ash.UUID.generate()
        },
        scope: scope
      )

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :say, attempt: 1, input: %{"objective" => "build"}},
        scope: scope
      )

    {:ok, scope: scope, stage: stage, run: run}
  end

  describe "a stage counts its continuations" do
    @tag subject: "Lagrange.Engine/begun-stage-has-none-already"
    test "🔒 a begun stage has none, and already names the session it will resume", ctx do
      assert ctx.stage.continuations == 0

      # ⚠️ NOT nil. `--session-id` assigns the id before launch, so `:begin`
      # mints it and the row names the session while the invocation is still
      # running -- which is what makes a continuation resumable at all. That
      # minting is pinned by `Acme.Engine.StageSessionTest`; asserted here
      # only because a counter that starts at zero against a session that
      # starts at nil would leave "nothing has happened yet" ambiguous.
      assert is_binary(ctx.stage.model_session_id)
    end

    @tag subject: "Lagrange.Engine/continuing-counts-one-leaves-attempt"
    test "🔒 continuing counts one and leaves the attempt alone", ctx do
      continued = Engine.continue_stage!(ctx.stage, scope: ctx.scope)

      assert continued.continuations == 1

      # ⚠️ The whole point of the second counter. A continuation that moved
      # `attempt` would be indistinguishable from a retry, and the retry budget
      # would be spent on a build that is working.
      assert continued.attempt == ctx.stage.attempt

      twice = Engine.continue_stage!(continued, scope: ctx.scope)

      assert twice.continuations == 2
      assert twice.attempt == ctx.stage.attempt
    end
  end

  describe "a stage is not continued while its app is down (agents/FR-1950)" do
    @describetag requirement: "agents/FR-1950"

    defmodule DownProbe do
      @behaviour Lagrange.Engine.ContinuationProbe
      @impl true
      def app_down?(_run), do: true
    end

    defmodule BrokenProbe do
      @behaviour Lagrange.Engine.ContinuationProbe
      @impl true
      def app_down?(_run), do: raise("the probe cannot read")
    end

    defp context(ctx),
      do: %Context{run: ctx.run, stage: ctx.stage, scope: ctx.scope, role_module: nil}

    @tag scenario: "agents/FR-1950/S1"
    test "agents/FR-1950/S1 the probe reports the app down", ctx do
      with_config(:lagrange_engine, %{Pipeline => [continuation_probe: DownProbe]})

      assert StageExecution.held_while_down(context(ctx), :continue) == :settle
      assert StageExecution.held_while_down(context(ctx), :exhausted) == :exhausted
      assert Engine.get_stage!(ctx.stage.id, scope: ctx.scope).continuations == 0

      with_config(:lagrange_engine, %{Pipeline => [continuation_probe: BrokenProbe]})
      assert StageExecution.held_while_down(context(ctx), :continue) == :continue
    end

    @tag scenario: "agents/FR-1950/S2"
    test "agents/FR-1950/S2 continuations back off" do
      with_config(:lagrange_engine, %{
        Pipeline => [continuation_delay_ms: 10, continuation_delay_cap_ms: 25]
      })

      assert Enum.map(1..3, &Pipeline.continuation_delay_ms/1) == [10, 20, 25]
    end

    @tag scenario: "agents/FR-1950/S3"
    test "agents/FR-1950/S3 no probe configured", ctx do
      with_config(:lagrange_engine, %{Pipeline => []})

      assert StageExecution.held_while_down(context(ctx), :continue) == :continue
      assert Pipeline.continuation_delay_ms(1) == 0
    end
  end

  describe "only a writing role continues on workspace changes (agents/FR-1951)" do
    @describetag requirement: "agents/FR-1951"

    defmodule WriterPipeline do
      use Lagrange.Engine.Flow

      roles do
        role(:say,
          module: Lagrange.Engine.Test.EchoRoles.Say,
          label: "Writing",
          description: "Writes the workspace.",
          workspace: :writes
        )
      end

      pipeline do
        stage(:say, next: :complete)
      end

      routes do
        route(:write, start: :say)
      end
    end

    setup %{run: run} do
      environment_id = RunWorkspace.environment_id(run)
      assert is_binary(environment_id)
      {:ok, root} = Workspace.ensure_workspace_for(run.tenant_id, environment_id)
      File.write!(Path.join(root, "existing.txt"), "the person's work")
      {:ok, root: root}
    end

    defp verdict(ctx, run, subtype) do
      context = %Context{run: run, stage: ctx.stage, scope: ctx.scope, role_module: nil}
      StageExecution.continuation_verdict(context, %{status: :error}, %{"subtype" => subtype})
    end

    @tag scenario: "agents/FR-1951/S1"
    test "agents/FR-1951/S1 a read-only role sees pre-existing changes", ctx do
      assert verdict(ctx, ctx.run, "success") == :settle
      assert File.read!(Path.join(ctx.root, "existing.txt")) == "the person's work"
      assert Engine.get_stage!(ctx.stage.id, scope: ctx.scope).continuations == 0
    end

    @tag scenario: "agents/FR-1951/S2"
    test "agents/FR-1951/S2 a writer may continue its work", ctx do
      assert verdict(ctx, %{ctx.run | pipeline: WriterPipeline}, "success") == :continue
    end

    @tag scenario: "agents/FR-1951/S3"
    test "agents/FR-1951/S3 the harness explicitly reports a turn limit", ctx do
      assert verdict(ctx, ctx.run, "error_max_turns") == :continue
    end
  end
end
