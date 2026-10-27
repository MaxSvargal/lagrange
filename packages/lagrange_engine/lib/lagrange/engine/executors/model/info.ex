defmodule Lagrange.Engine.Executors.Model.Info do
  @moduledoc """
  Reads the model executor's options of a role (`agents/FR-461`), flattened
  from their concerns to the names the engine reads (`engine/FR-472`).
  """

  alias Lagrange.Engine.Executors.Model.RoleOptions
  alias Lagrange.Engine.RoleOptions, as: Options

  @doc "`role`'s model options as a keyword list, the defaults for a role declaring none."
  @spec role_options(module() | map(), atom()) :: keyword()
  def role_options(dsl, role) do
    dsl
    |> Spark.Dsl.Extension.get_entities([:model])
    |> Enum.find(%RoleOptions{}, &(&1.role == role))
    |> flatten()
  end

  @doc "`options`' grouped values by option name, each missing one at its default."
  @spec flatten(RoleOptions.t()) :: keyword()
  def flatten(%RoleOptions{} = options) do
    for option <- Options.model() do
      declared = Map.fetch!(options, option.concern) || []
      {option.name, Keyword.get(declared, Options.key(option), option.default)}
    end
  end
end
