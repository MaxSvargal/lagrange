defmodule Lagrange.Resource.Verifiers.RowLevelSecurity do
  @moduledoc """
  Fails the build of a resource that opts out of the derived row-level
  security policy without saying why (`platform/FR-248`): `derive?(false)`
  needs a non-blank `reason` naming the barrier that keeps the table's
  tenants apart.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    reason = Verifier.get_option(dsl, [:row_level_security], :reason)

    if Verifier.get_option(dsl, [:row_level_security], :derive?, true) == false and
         (not is_binary(reason) or String.trim(reason) == "") do
      module = Verifier.get_persisted(dsl, :module)

      {:error,
       DslError.exception(
         module: module,
         path: [:row_level_security, :reason],
         message:
           "#{inspect(module)}: `row_level_security derive?(false)` has no `reason`; " <>
             "name the barrier that keeps this table's tenants apart, as " <>
             ~s{`reason("the product keeps its own tenant_isolation policy on tenant_id")`}
       )}
    else
      :ok
    end
  end
end
