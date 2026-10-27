defmodule Lagrange.Engine.BriefingTest do
  @moduledoc """
  What a run records about the briefing that settled it (`agents/briefing`).

  ## The column, not the stage transition

  Every assertion here reads `briefed_at` off a fresh row. `Lagrange.Engine.Roles.Base`'s
  moduledoc records why: a test that watched the happy path call the stages in
  order passes against an implementation with no guard at all, because nothing
  ever attempted the illegal ordering.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: unstated -- an unbriefed run is admitted and reads as unbriefed, not as failed

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    project = Generators.Projects.project(owner_ref: tenant_id, name: "briefing")
    scope = tenant_opts(tenant_id)
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "briefing"}, scope)

    %{tenant_id: tenant_id, project: project, thread: thread, scope: scope}
  end

  describe "a run that has not been briefed" do
    @tag subject: "Lagrange.Engine/still-admitted-reads-unbriefed-rather"
    test "🔒 is still admitted, and reads as unbriefed rather than failing", ctx do
      run = admit(ctx)

      assert Lagrange.Engine.run_facts(run, authorize?: false).brief == nil

      assert Lagrange.Engine.run_facts(run, authorize?: false).briefed_at == nil,
             """
             Both columns are nilable with no backfill. A run admitted before
             the briefing existed -- and a run whose briefing has not settled
             yet -- are real states, not gaps. Admission refusing one would
             make this change a migration of every historical row.
             """

      reread = Engine.get_run!(run.id, ctx.scope)
      assert Lagrange.Engine.run_facts(reread, authorize?: false).brief == nil
      assert Lagrange.Engine.run_facts(reread, authorize?: false).briefed_at == nil
    end
  end

  defp admit(ctx) do
    Engine.admit_run!(
      %{
        tenant_id: ctx.tenant_id,
        thread_id: ctx.thread.id,
        project_id: ctx.project.id,
        route: :echo,
        instruction: "write the storefront copy"
      },
      ctx.scope
    )
  end
end
