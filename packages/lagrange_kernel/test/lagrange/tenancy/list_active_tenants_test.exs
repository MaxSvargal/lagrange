defmodule Lagrange.Tenancy.ListActiveTenantsTest do
  @moduledoc """
  The set of active tenants an `AshOban` trigger fans out across must come
  from `Lagrange.Tenancy.list_active_tenants/1`, not a second query that happens
  to agree today.

  ## Why this is not a runtime comparison

  The obvious test enqueues both fan-outs and asserts the tenant sets they
  produce are equal. That test passes vacuously with zero active tenants --
  two empty lists are always equal -- and it still cannot tell "the same
  function" apart from "two different queries that coincidentally return the
  same rows right now." A second, independent enumeration (a new helper that
  re-implements `where(active?: true)` instead of calling
  `Lagrange.Tenancy.list_active_tenants/1`) would read identically in every test
  fixture and diverge only later, in production, the moment the two queries'
  filters drift -- silently, because nothing here would have caught it.

  So this asserts on the SOURCE, not the OUTPUT:
  `Lagrange.Tenancy.ListActiveTenants.list_tenants/1` (the `AshOban.ListTenants`
  callback every trigger's `oban do` block declares, D6/5b.1) must contain,
  in its own compiled code, a call to the exact MFA
  `Lagrange.Tenancy.list_active_tenants/1`. If it is rewritten to build its own
  query instead of calling that function -- even one that returns identical rows today -- this fails,
  because the call this test looks for is gone from the abstract code,
  regardless of what the rewritten query happens to return.
  """
  use ExUnit.Case, async: true
  # guards: agents-runs requirement: convergence is enqueued one tenant at a time

  @shared_source {Lagrange.Tenancy, :list_active_tenants, 1}

  describe "the shared tenant source (D6)" do
    @tag subject: "Lagrange.Tenancy/axonn-tenancy-listactivetenants-ashoban-listtenants"
    test "Lagrange.Tenancy.ListActiveTenants (the AshOban.ListTenants callback) calls it" do
      calls = mfas_called_by(Lagrange.Tenancy.ListActiveTenants)

      assert @shared_source in calls,
             """
             Lagrange.Tenancy.ListActiveTenants.list_tenants/1 no longer calls
             Lagrange.Tenancy.list_active_tenants/1.

             Every AshOban trigger's `oban do` block declares
             `list_tenants(Lagrange.Tenancy.ListActiveTenants)` on the strength of
             this module being backed by the one shared query. If this module now
             builds its own query, or calls something else, the triggers' tenant
             set is a second enumeration that happens to match today.
             """
    end

    @tag subject: "Lagrange.Tenancy/module-stopped-calling-shared-function"
    test "a module that stopped calling the shared function would be caught here" do
      # A cheap proof this test can actually fail, rather than trusting the two
      # assertions above by construction: a module that plainly does NOT call
      # `Lagrange.Tenancy.list_active_tenants/1` -- because it calls a different
      # function of the same name and arity on a different module -- must not
      # satisfy the same assertion. Lives under `test/support`
      # (`Lagrange.Platform.TestSupport.FakeIndependentTenantEnumeration`) rather than
      # inline here, because `mix test` compiles a module defined inside a
      # `test/*.exs` file in memory -- no `.beam` file on disk for
      # `:code.which/1` to find -- while `test/support` compiles to a real one.
      refute @shared_source in mfas_called_by(
               Lagrange.Platform.TestSupport.FakeIndependentTenantEnumeration
             )
    end
  end

  # Walks a module's own compiled abstract code (`:beam_lib` chunks) for every
  # remote call it makes, and returns each as `{module, function, arity}`. This
  # is a static read of what the module's source actually calls -- not a trace
  # of what runs, which depends on which clauses execute this time, and not a
  # runtime stub, which only proves the call exists when the test happens to
  # take that branch.
  defp mfas_called_by(module) do
    path = :code.which(module)

    {:ok, {^module, [{:abstract_code, {:raw_abstract_v1, forms}}]}} =
      :beam_lib.chunks(path, [:abstract_code])

    collect_calls(forms, [])
  end

  defp collect_calls({:call, _line, {:remote, _, {:atom, _, mod}, {:atom, _, fun}}, args}, acc) do
    acc = [{mod, fun, length(args)} | acc]
    Enum.reduce(args, acc, &collect_calls/2)
  end

  defp collect_calls(tuple, acc) when is_tuple(tuple) do
    tuple |> Tuple.to_list() |> Enum.reduce(acc, &collect_calls/2)
  end

  defp collect_calls(list, acc) when is_list(list) do
    Enum.reduce(list, acc, &collect_calls/2)
  end

  defp collect_calls(_other, acc), do: acc
end
