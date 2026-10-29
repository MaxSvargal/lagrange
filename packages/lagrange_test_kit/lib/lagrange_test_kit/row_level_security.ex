defmodule LagrangeTestKit.RowLevelSecurity do
  @moduledoc """
  Runs a body with row-level security on for the given tables
  (`testing/FR-304`).

  The run's role owns the tables and is no superuser, so `FORCE` binds it to
  the policies as it binds the product's app role; without `FORCE` it is
  exempt, as the system role is. Call it inside the test's sandbox
  transaction, from a test that is not `async` (an `async: true` test is
  refused): the `ALTER TABLE`s roll back with the test and lock the tables
  until then.
  """

  @doc "Runs `fun` with the policies on `tables` enforced on the run's role."
  @spec enforced(module(), [String.t()], (-> result)) :: result when result: term()
  def enforced(repo, tables, fun),
    do: with_clause(repo, tables, "ENABLE ROW LEVEL SECURITY, FORCE ROW LEVEL SECURITY", fun)

  @doc "Runs `fun` with row-level security on `tables` and the run's role exempt, as the system role is."
  @spec bypassing(module(), [String.t()], (-> result)) :: result when result: term()
  def bypassing(repo, tables, fun),
    do: with_clause(repo, tables, "ENABLE ROW LEVEL SECURITY, NO FORCE ROW LEVEL SECURITY", fun)

  defp with_clause(repo, tables, clause, fun) do
    if LagrangeTestKit.State.async?() do
      raise ArgumentError,
            "row-level security alters every tenant table for the test; it needs async: false"
    end

    %{rows: [[exempt]]} =
      repo.query!("SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user")

    if exempt do
      raise ArgumentError,
            "the test database's role bypasses row-level security, so no policy would bind it"
    end

    Enum.each(tables, &repo.query!(~s{ALTER TABLE "#{&1}" #{clause}}))
    fun.()
  end
end
