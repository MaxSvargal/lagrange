defmodule Lagrange.Engine.RunRecordFactTest do
  @moduledoc """
  `agents/FR-540/S1` -- a declared fact is recorded and read back.
  `agents/FR-540/S2` -- an undeclared fact is refused.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, scope: :platform_admin]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "facts")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "f"}, scope: scope)

    run =
      %{
        tenant_id: tenant.id,
        thread_id: thread.id,
        project_id: project.id,
        pipeline: :fact_probe,
        route: :fact_probe,
        instruction: "note it"
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :noter}, scope: scope)

    %{run: run}
  end

  defp types(run, scope),
    do: run.id |> Engine.list_run_artifacts!(scope: scope) |> Enum.map(& &1.type)

  @tag subject: "Lagrange.Engine/run-fact-declared-recorded-in-tenant"
  test "agents/FR-540/S1 -- a declared fact is recorded and read back in its tenant only", ctx do
    content = %{"goal" => "a bakery site"}

    assert {:ok, _run} = Engine.record_run_artifact(ctx.run, :memo, content, scope: ctx.scope)

    assert %{content: ^content} = Engine.latest_artifact!(ctx.run.id, :memo, scope: ctx.scope)

    {:ok, other} =
      Lagrange.Scope.for_tenant(Generators.Tenancy.active_tenant(),
        actor: Generators.Accounts.normal_actor()
      )

    refute match?({:ok, %{}}, Engine.latest_artifact(ctx.run.id, :memo, scope: other))
  end

  @tag subject: "Lagrange.Engine/run-fact-undeclared-refused"
  test "agents/FR-540/S2 -- an undeclared fact is refused, naming it and the declared types",
       ctx do
    before = types(ctx.run, ctx.scope)

    assert {:error, %Ash.Error.Invalid{} = error} =
             Engine.record_run_artifact(ctx.run, :shape, %{"pages" => []}, scope: ctx.scope)

    message = Exception.message(error)
    assert message =~ ":shape"
    assert message =~ ":memo"
    assert message =~ ":stage_output"

    assert types(ctx.run, ctx.scope) == before
    assert Engine.get_run!(ctx.run.id, scope: ctx.scope).updated_at == ctx.run.updated_at

    assert {:error, %Ash.Error.Invalid{} = refused} =
             Engine.record_run_attachment(ctx.run, :items, %{"x" => 1}, scope: ctx.scope)

    assert Exception.message(refused) =~ ":items"
    assert Exception.message(refused) =~ ":sandbox"
  end
end
