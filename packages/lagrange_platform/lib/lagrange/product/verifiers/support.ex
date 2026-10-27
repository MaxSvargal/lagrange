defmodule Lagrange.Product.Verifiers.Support do
  @moduledoc "Shapes a product declaration's error so it names the value and the declaring file."
  @moduledoc tier: :internal

  alias Spark.Dsl.Verifier

  @spec error(map(), [atom()], struct() | nil, String.t()) :: Spark.Error.DslError.t()
  def error(dsl, path, entity, message) do
    file = Verifier.get_persisted(dsl, :file)

    Spark.Error.DslError.exception(
      module: Verifier.get_persisted(dsl, :module),
      path: path,
      location: entity && Spark.Dsl.Entity.anno(entity),
      message: "#{message} (declared in #{Path.relative_to_cwd(to_string(file))})"
    )
  end

  @spec verdict([Spark.Error.DslError.t()]) :: :ok | {:error, [Spark.Error.DslError.t()]}
  def verdict([]), do: :ok
  def verdict(errors), do: {:error, errors}
end
