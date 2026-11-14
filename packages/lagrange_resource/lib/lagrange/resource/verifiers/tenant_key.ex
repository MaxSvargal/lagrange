defmodule Lagrange.Resource.Verifiers.TenantKey do
  @moduledoc """
  Fails the build of a resource whose `tenant_content` key and attribute
  multitenancy name different attributes (`platform/FR-248`): the derived
  row-level security policy and Ash's tenant filter would read different
  columns.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    key = Verifier.get_option(dsl, [:tenant_content], :key)
    attribute = Verifier.get_option(dsl, [:multitenancy], :attribute)

    if Verifier.get_option(dsl, [:multitenancy], :strategy) == :attribute and
         not is_nil(key) and not is_nil(attribute) and key != attribute do
      module = Verifier.get_persisted(dsl, :module)

      {:error,
       DslError.exception(
         module: module,
         path: [:tenant_content, :key],
         message:
           "#{inspect(module)}: the `tenant_content` key #{inspect(key)} and the multitenancy " <>
             "attribute #{inspect(attribute)} differ; name one attribute in both, so the " <>
             "row-level security policy and Ash's tenant filter read the same column"
       )}
    else
      :ok
    end
  end
end
