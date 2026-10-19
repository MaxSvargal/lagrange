defmodule Axonn.Engine.InvariantsTest do
  @moduledoc """
  `Axonn.Engine.Invariants` (`agents/FR-265`): a broken rule is a wall of
  kind `:invariant`, counted on repeat, with when it was repaired; a rule
  that raises fails nothing.
  """
  # Sync: replaces the registry's rules in the app env.
  use Axonn.Engine.Test.DataCase, async: false

  @moduletag :capture_log

  alias Axonn.Engine
  alias Axonn.Engine.Invariants
  alias Axonn.Engine.Test.Generators

  defmodule AlwaysBroken do
    @moduledoc false
    @behaviour Axonn.Engine.Invariant
    def code, do: :always_broken
    def subjects({:run, run_id}), do: [%{run_id: run_id}]
    def subjects(_tenant), do: []
    def check(_subject), do: {:broken, %{"why" => "always"}}
    def repair(_subject, _facts), do: :none
  end

  defmodule Repairable do
    @moduledoc false
    @behaviour Axonn.Engine.Invariant
    def code, do: :repairable
    def subjects({:run, run_id}), do: [%{run_id: run_id}]
    def subjects(_tenant), do: []
    def check(_subject), do: {:broken, %{}}
    def repair(_subject, _facts), do: :ok
  end

  defmodule Raises do
    @moduledoc false
    @behaviour Axonn.Engine.Invariant
    def code, do: :raises
    def subjects({:run, run_id}), do: [%{run_id: run_id}]
    def subjects(_tenant), do: []
    def check(_subject), do: raise("the check broke")
    def repair(_subject, _facts), do: :ok
  end

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    previous = Application.get_env(:axonn_engine, Invariants)
    on_exit(fn -> restore(previous) end)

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
    env = Application.get_env(:axonn_engine, Invariants, [])
    Application.put_env(:axonn_engine, Invariants, Keyword.put(env, :rules, rules))
  end

  defp restore(nil), do: Application.delete_env(:axonn_engine, Invariants)
  defp restore(previous), do: Application.put_env(:axonn_engine, Invariants, previous)

  @tag subject: "Axonn.Engine/same-broken-rule-one-run"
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

  @tag subject: "Axonn.Engine/repaired-rule-s-wall-says"
  test "a repaired rule's wall says when it was repaired", ctx do
    rules([Repairable])

    assert :ok = Invariants.check_run(ctx.run.id)

    assert [wall] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
    assert wall.kind == :invariant
    assert %DateTime{} = wall.repaired_at
  end

  @tag subject: "Axonn.Engine/rule-raises-records-nothing-stops"
  test "a rule that raises records nothing and stops no other rule", ctx do
    rules([Raises, AlwaysBroken])

    assert :ok = Invariants.check_run(ctx.run.id)

    assert [%{code: :always_broken}] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
  end

end
