defmodule LagrangeAdminWeb.ProductAdmin.Verifiers do
  @moduledoc "Shapes a product admin declaration's error so it names the value and the declaring file."
  @moduledoc tier: :internal

  alias Spark.Dsl.Verifier

  @spec error(map(), [atom() | String.t()], struct(), String.t()) :: Spark.Error.DslError.t()
  def error(dsl, path, entity, message) do
    file = Verifier.get_persisted(dsl, :file)

    Spark.Error.DslError.exception(
      module: Verifier.get_persisted(dsl, :module),
      path: path,
      location: Spark.Dsl.Entity.anno(entity),
      message: "#{message} (declared in #{Path.relative_to_cwd(to_string(file))})"
    )
  end

  @spec declaration(map()) :: LagrangeAdminWeb.ProductAdmin.Validate.declaration()
  def declaration(dsl) do
    Map.new(
      [:pages, :run_sections, :tenant_sections, :prompt_previews],
      &{&1, Verifier.get_entities(dsl, [&1])}
    )
  end

  @spec raise_all([LagrangeAdminWeb.ProductAdmin.Validate.located()], map()) ::
          :ok | {:error, [Spark.Error.DslError.t()]}
  def raise_all(located, dsl) do
    located
    |> Enum.map(fn {_kind, path, entity, message} -> error(dsl, path, entity, message) end)
    |> verdict()
  end

  @spec verdict([Spark.Error.DslError.t()]) :: :ok | {:error, [Spark.Error.DslError.t()]}
  def verdict([]), do: :ok
  def verdict(errors), do: {:error, errors}
end
