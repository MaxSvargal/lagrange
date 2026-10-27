defmodule Lagrange.Engine.Pipeline.Dsl.Role do
  @moduledoc "A declared role, or a retired one rows still carry."
  @moduledoc tier: :internal
  defstruct [
              :name,
              :module,
              :label,
              :unnamed_pass,
              :not_implemented,
              :reads_as,
              :pass,
              :implemented_by,
              :__spark_metadata__,
              description: "",
              retired?: false,
              shared?: false
            ] ++
              for(
                option <- Lagrange.Engine.RoleOptions.of(:role),
                do: {option.name, option.default}
              ) ++ Enum.map(Lagrange.Engine.Flow.Step.model_options(), &{&1, nil})

  @type t :: %__MODULE__{}
end
