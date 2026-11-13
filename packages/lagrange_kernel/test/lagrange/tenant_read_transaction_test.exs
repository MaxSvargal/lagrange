defmodule Lagrange.Platform.TenantReadTransactionTest do
  @moduledoc """
  An Ash read of a tenant table outside a transaction runs in its tenant's
  transaction while row-level security is on (`platform/FR-249`).
  """
  # Sync: app_env, shared_sandbox -- it sets the row-level security switch, and enforcing alters every tenant table, locking it for every test until the sandbox rolls back.
  use Lagrange.Platform.DataCase, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Platform.RowLevelSecurity
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Platform.TestSupport.TenantNote
  alias Lagrange.Platform.TestSupport.TenantNoteMark
  alias Lagrange.Platform.TestRepo
  alias LagrangeTestKit.RowLevelSecurity, as: Enforce

  @outside "read outside a transaction"

  defp switch_on,
    do: LagrangeTestKit.Config.with_config(:lagrange_kernel, row_level_security: true)

  defp no_tenant, do: TestRepo.query!("SELECT set_config('lagrange.tenant', '', true)")

  defp bodies({:ok, notes}), do: notes |> Enum.map(& &1.body) |> Enum.sort()

  defp mark(note, points, scope),
    do: Ash.create!(TenantNoteMark, %{note_id: note.id, points: points}, scope: scope)

  defp answers(scope) do
    for answer <- [
          fn -> Ash.count!(TenantNote, scope: scope) end,
          fn -> Ash.aggregate!(TenantNoteMark, {:total, :sum, field: :points}, scope: scope) end,
          fn -> Ash.exists?(TenantNote, scope: scope) end,
          fn ->
            [scope: scope, load: [:mark_count]]
            |> Notes.list_notes!()
            |> Map.new(&{&1.body, &1.mark_count})
          end
        ] do
      no_tenant()
      answer.()
    end
  end

  describe "with row-level security on" do
    setup do
      {a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {b, scope_b} = Generators.Tenancy.tenant_with_scope()
      {:ok, a1} = Notes.create_note("a-1", scope: scope_a)
      {:ok, _} = Notes.create_note("a-2", scope: scope_a)
      {:ok, b1} = Notes.create_note("b-1", scope: scope_b)
      mark(a1, 3, scope_a)
      mark(a1, 4, scope_a)
      mark(b1, 10, scope_b)
      switch_on()
      no_tenant()
      %{a: a, b: b, scope_a: scope_a, scope_b: scope_b}
    end

    @tag subject: "platform/FR-249/S1"
    test "a code interface read outside a transaction returns its tenant's rows only", ctx do
      log =
        capture_log(fn ->
          Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
            assert bodies(Notes.list_notes(scope: ctx.scope_a)) == ["a-1", "a-2"]
            assert bodies(Notes.list_notes(scope: ctx.scope_b)) == ["b-1"]
          end)
        end)

      refute log =~ @outside
    end

    @tag subject: "platform/FR-249/S2"
    test "counts, a sum, existence and a loaded aggregate answer over the tenant's rows only",
         ctx do
      LagrangeTestKit.Config.with_config(:lagrange_kernel, row_level_security: false)
      off = answers(ctx.scope_a)
      assert off == [2, %{total: 7}, true, %{"a-1" => 2, "a-2" => 0}]

      switch_on()

      assert Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn -> answers(ctx.scope_a) end) ==
               off
    end
  end

  describe "the transaction-local tenant" do
    setup do
      {_a, scope_a} = Generators.Tenancy.tenant_with_scope()

      pid =
        start_supervised!({TestRepo, name: nil, pool: DBConnection.ConnectionPool, pool_size: 1})

      TestRepo.put_dynamic_repo(pid)
      switch_on()
      %{scope_a: scope_a}
    end

    @tag subject: "platform/FR-249/S6"
    test "the tenant a read set is gone on the connection's next checkout", ctx do
      tenant = Lagrange.Scope.tenant_id(ctx.scope_a)
      setting = "SELECT NULLIF(current_setting('lagrange.tenant', true), ''), pg_backend_pid()"
      me = self()
      event = TestRepo.config()[:telemetry_prefix] ++ [:query]

      handler = fn _event, _measure, %{query: sql, params: params}, _ ->
        if sql =~ "set_config", do: send(me, {:set, params})
      end

      :telemetry.attach("fr-249-s6", event, handler, nil)
      on_exit(fn -> :telemetry.detach("fr-249-s6") end)

      %{rows: [[nil, backend]]} = TestRepo.query!(setting)
      assert {:ok, _} = Notes.list_notes(scope: ctx.scope_a)
      assert_received {:set, ["lagrange.tenant", ^tenant]}
      assert %{rows: [[nil, ^backend]]} = TestRepo.query!(setting)
    end
  end
end
