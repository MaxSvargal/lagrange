defmodule Axonn.Tenancy.ListActiveTenantsTest do
  @moduledoc """
  The set of active tenants an
  `AshOban` trigger fans out across and the set `Axonn.Tenancy.Workers.AllTenantsWorker`
  fans a periodic worker across must be the SAME source, not two queries that
  happen to agree today.

  ## Why this is not a runtime comparison

  The obvious test enqueues both fan-outs and asserts the tenant sets they
  produce are equal. That test passes vacuously with zero active tenants --
  two empty lists are always equal -- and it still cannot tell "the same
  function" apart from "two different queries that coincidentally return the
  same rows right now." A second, independent enumeration (a new helper that
  re-implements `where(active?: true)` instead of calling
  `Axonn.Tenancy.list_active_tenants/1`) would read identically in every test
  fixture and diverge only later, in production, the moment the two queries'
  filters drift -- silently, because nothing here would have caught it.

  So this asserts on the SOURCE, not the OUTPUT: both
  `Axonn.Tenancy.ListActiveTenants.list_tenants/1` (the `AshOban.ListTenants`
  callback every trigger's `oban do` block declares, D6/5b.1) and
  `Axonn.Tenancy.Workers.AllTenantsWorker.perform/1` must contain, in their own
  compiled code, a call to the exact MFA `Axonn.Tenancy.list_active_tenants/1`.
  If either is rewritten to build its own query instead of calling that
  function -- even one that returns identical rows today -- this fails,
  because the call this test looks for is gone from the abstract code,
  regardless of what the rewritten query happens to return.
  """
  use ExUnit.Case, async: true
  # guards: agents-runs requirement: convergence is enqueued one tenant at a time

  @shared_source {Axonn.Tenancy, :list_active_tenants, 1}

  describe "the shared tenant source (D6)" do
    @tag subject: "Axonn.Tenancy/axonn-tenancy-listactivetenants-ashoban-listtenants"
    test "Axonn.Tenancy.ListActiveTenants (the AshOban.ListTenants callback) calls it" do
      calls = mfas_called_by(Axonn.Tenancy.ListActiveTenants)

      assert @shared_source in calls,
             """
             Axonn.Tenancy.ListActiveTenants.list_tenants/1 no longer calls
             Axonn.Tenancy.list_active_tenants/1.

             Every AshOban trigger's `oban do` block declares
             `list_tenants(Axonn.Tenancy.ListActiveTenants)` on the strength of
             this module being backed by the one shared query. If this module now
             builds its own query, or calls something else, the trigger's tenant
             set and AllTenantsWorker's tenant set are no longer guaranteed to
             agree -- they are two enumerations that happen to match today.
             """
    end

    @tag subject: "Axonn.Tenancy/axonn-tenancy-workers-alltenantsworker-calls"
    test "Axonn.Tenancy.Workers.AllTenantsWorker calls it" do
      calls = mfas_called_by(Axonn.Tenancy.Workers.AllTenantsWorker)

      assert @shared_source in calls,
             """
             Axonn.Tenancy.Workers.AllTenantsWorker.perform/1 no longer calls
             Axonn.Tenancy.list_active_tenants/1.

             This is the worker's own fan-out source (`fan_out_shape` test suite,
             `scheduled_work_test.exs`). If it now builds its own query instead of
             calling the shared function, its tenant set is a second, independent
             enumeration -- exactly what this test exists to catch.
             """
    end

    @tag subject: "Axonn.Tenancy/module-stopped-calling-shared-function"
    test "a module that stopped calling the shared function would be caught here" do
      # A cheap proof this test can actually fail, rather than trusting the two
      # assertions above by construction: a module that plainly does NOT call
      # `Axonn.Tenancy.list_active_tenants/1` -- because it calls a different
      # function of the same name and arity on a different module -- must not
      # satisfy the same assertion. Lives under `test/support`
      # (`Axonn.Platform.TestSupport.FakeIndependentTenantEnumeration`) rather than
      # inline here, because `mix test` compiles a module defined inside a
      # `test/*.exs` file in memory -- no `.beam` file on disk for
      # `:code.which/1` to find -- while `test/support` compiles to a real one.
      refute @shared_source in mfas_called_by(Axonn.Platform.TestSupport.FakeIndependentTenantEnumeration)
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
