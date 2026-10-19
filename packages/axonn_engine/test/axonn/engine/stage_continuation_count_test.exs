defmodule Axonn.Engine.StageContinuationCountTest do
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
  use Axonn.Engine.Test.DataCase, async: true

  alias Axonn.Engine
  alias Axonn.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "continuations")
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

    {:ok, scope: scope, stage: stage}
  end

  describe "a stage counts its continuations" do
    @tag subject: "agents-runs/stage-continuation-count/begun-stage-has-none-already"
    test "🔒 a begun stage has none, and already names the session it will resume", ctx do
      assert ctx.stage.continuations == 0

      # ⚠️ NOT nil. `--session-id` assigns the id before launch, so `:begin`
      # mints it and the row names the session while the invocation is still
      # running -- which is what makes a continuation resumable at all. That
      # minting is pinned by `Axonn.Engine.StageSessionTest`; asserted here
      # only because a counter that starts at zero against a session that
      # starts at nil would leave "nothing has happened yet" ambiguous.
      assert is_binary(ctx.stage.model_session_id)
    end

    @tag subject: "Axonn.Engine/continuing-counts-one-leaves-attempt"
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
end
