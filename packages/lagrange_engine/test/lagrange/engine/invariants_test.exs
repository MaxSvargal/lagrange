defmodule Lagrange.Engine.InvariantsTest do
  @moduledoc """
  `Lagrange.Engine.Invariants` (`agents/FR-265`): a broken rule is a wall of
  kind `:invariant`, counted on repeat, with when it was repaired; a rule
  that raises fails nothing.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  @moduletag :capture_log

  alias Lagrange.Engine
  alias Lagrange.Engine.Invariants
  alias Lagrange.Engine.Test.Generators

  defmodule AlwaysBroken do
    @moduledoc false
    @behaviour Lagrange.Engine.Invariant
    def code, do: :always_broken
    def subjects({:run, run_id}), do: [%{run_id: run_id}]
    def subjects(_tenant), do: []
    def check(_subject), do: {:broken, %{"why" => "always"}}
    def repair(_subject, _facts), do: :none
  end

  defmodule Repairable do
    @moduledoc false
    @behaviour Lagrange.Engine.Invariant
    def code, do: :repairable
    def subjects({:run, run_id}), do: [%{run_id: run_id}]
    def subjects(_tenant), do: []
    def check(_subject), do: {:broken, %{}}
    def repair(_subject, _facts), do: :ok
  end

  defmodule Raises do
    @moduledoc false
    @behaviour Lagrange.Engine.Invariant
    def code, do: :raises
    def subjects({:run, run_id}), do: [%{run_id: run_id}]
    def subjects(_tenant), do: []
    def check(_subject), do: raise("the check broke")
    def repair(_subject, _facts), do: :ok
  end

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "invariants")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "invariants"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "design"
        },
        scope: scope
      )

    {:ok, run: run, admin: Generators.Accounts.platform_admin()}
  end

  defp rules(rules) do
    env = Lagrange.Config.get_env(:lagrange_engine, Invariants, [])
    with_config(:lagrange_engine, %{Invariants => Keyword.put(env, :rules, rules)})
  end

  @tag subject: "Lagrange.Engine/same-broken-rule-one-run"
  test "the same broken rule on one run twice is one invariant wall counting 2", ctx do
    rules([AlwaysBroken])

    assert :ok = Invariants.check_run(ctx.run.id)
    assert :ok = Invariants.check_run(ctx.run.id)

    assert [wall] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
    assert wall.code == :always_broken
    assert wall.kind == :invariant
    assert wall.detail["count"] == 2
    assert wall.detail["why"] == "always"
    assert wall.repaired_at == nil
  end

  @tag subject: "Lagrange.Engine/repaired-rule-s-wall-says"
  test "a repaired rule's wall says when it was repaired", ctx do
    rules([Repairable])

    assert :ok = Invariants.check_run(ctx.run.id)

    assert [wall] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
    assert wall.kind == :invariant
    assert %DateTime{} = wall.repaired_at
  end

  @tag subject: "Lagrange.Engine/rule-raises-records-nothing-stops"
  test "a rule that raises records nothing and stops no other rule", ctx do
    rules([Raises, AlwaysBroken])

    assert :ok = Invariants.check_run(ctx.run.id)

    assert [%{code: :always_broken}] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
  end
end
