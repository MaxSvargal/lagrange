defmodule Axonn.Engine.Executors.Model.Info do
  @moduledoc "Reads the model executor's options of a role (`agents/FR-461`)."

  alias Axonn.Engine.Executors.Model.RoleOptions
  alias Axonn.Engine.Flow.Step

  @doc "`role`'s model options as a keyword list, the defaults for a role declaring none."
  @spec role_options(module() | map(), atom()) :: keyword()
  def role_options(dsl, role) do
    options =
      dsl
      |> Spark.Dsl.Extension.get_entities([:model])
      |> Enum.find(%RoleOptions{}, &(&1.role == role))

    for key <- Step.model_options(), do: {key, Map.fetch!(options, key)}
  end
end
