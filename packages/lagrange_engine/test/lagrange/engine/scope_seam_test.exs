defmodule Lagrange.Engine.ScopeSeamTest do
  @moduledoc """
  `Lagrange.Scope` supplies what this domain's policies read (007 T001-T006).

  ## Why this file exists separately, and why it pays for a real schema

  Every policy in `Lagrange.Engine` scopes on `^context(:tenant_id)`.
  `Axonn.Engine.SkeletonTest` supplies that context by hand, which makes it fast
  and proves the policies *work* -- and proves nothing about whether anything in
  the platform ever supplies it. That is the corpus's eighth failure mode
  exactly: two halves, each correct, with no test crossing between them.

  So this file goes the long way round: a real tenant, a real
  `Lagrange.Scope.for_tenant/2`, and the scope handed to the code interface the way
  a caller would. It costs a provisioned PostgreSQL schema and an `async: false`
  slot, and it is worth it once.

  ⚠️ **The actor is deliberately not a platform admin.** `Generators.Accounts.platform_admin/1`
  is the usual way to get anything done in this suite, and here it would trip the
  `bypass` at the top of every policy -- so the whole file would pass with the
  tenant scoping deleted.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  # guards: unstated -- a scope built by Lagrange.Scope carries the tenant the agents policies read

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, scope: :normal_actor]
  setup %{scope: scope_a, tenant: tenant_a} do
    tenant_b = Generators.Tenancy.active_tenant()

    {:ok, scope_b} =
      Lagrange.Scope.for_tenant(tenant_b, actor: Generators.Accounts.normal_actor())

    project_a = Generators.Projects.project(owner_ref: tenant_a.id, name: "seam-a")

    {:ok,
     tenant_a: tenant_a,
     tenant_b: tenant_b,
     scope_a: scope_a,
     scope_b: scope_b,
     project_a: project_a}
  end

  @tag subject: "Lagrange.Engine/scope-built-axonn-scope-carries"
  test "a scope built by Lagrange.Scope carries the tenant these policies read", ctx do
    # If `Ash.Scope.ToOpts.get_context/1` ever stopped supplying `:tenant_id`,
    # this create is the first thing that would fail -- and every hand-built
    # context in the fast suite would go on passing.
    thread =
      Engine.open_thread!(
        ctx.tenant_a.id,
        ctx.project_a.id,
        %{title: "through the seam"},
        scope: ctx.scope_a
      )

    assert Engine.get_thread!(thread.id, scope: ctx.scope_a).id == thread.id

    run =
      Engine.admit_run!(
        %{
          tenant_id: ctx.tenant_a.id,
          thread_id: thread.id,
          project_id: ctx.project_a.id,
          route: :echo,
          instruction: "build the thing",
          scope_snapshot: %{"tenant_id" => ctx.tenant_a.id}
        },
        scope: ctx.scope_a
      )

    assert Engine.get_run!(run.id, scope: ctx.scope_a).tenant_id == ctx.tenant_a.id
  end

  @tag subject: "Lagrange.Engine/second-tenant-s-scope-reaches"
  test "a second tenant's scope reaches none of it", ctx do
    thread =
      Engine.open_thread!(ctx.tenant_a.id, ctx.project_a.id, %{}, scope: ctx.scope_a)

    assert Engine.list_threads!(scope: ctx.scope_b) == []

    assert {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{} | _]}} =
             Engine.get_thread(thread.id, scope: ctx.scope_b)

    assert {:error, %Ash.Error.Forbidden{}} =
             Engine.open_thread(ctx.tenant_b.id, ctx.project_a.id, %{}, scope: ctx.scope_b)
  end

  @tag subject: "Lagrange.Engine/guard-file-s-actor-does"
  test "the guard: this file's actor does not trip the admin bypass", ctx do
    # Without this, deleting every tenant policy would leave the file green.
    refute Generators.Accounts.normal_actor().platform_admin?

    admin_scope =
      ctx.tenant_b
      |> Lagrange.Scope.for_tenant(actor: Generators.Accounts.platform_admin())
      |> then(fn {:ok, s} -> s end)

    thread =
      Engine.open_thread!(ctx.tenant_a.id, ctx.project_a.id, %{}, scope: ctx.scope_a)

    # An admin *does* see across tenants -- which is what makes the refusal
    # above attributable to the tenant policy rather than to the row being
    # absent or the read being broken.
    assert Engine.get_thread!(thread.id, scope: admin_scope).id == thread.id
  end
end
