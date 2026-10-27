defmodule Lagrange.Engine.Executors.Model.RoleOptions do
  @moduledoc """
  The model executor's options for one role (`agents/FR-461`), grouped by
  concern (`engine/FR-472`). A flat option's field is set only to be
  refused; `Lagrange.Engine.Executors.Model.Info` reads the grouped ones.
  """
  @moduledoc tier: :internal
  defstruct [:role, :__spark_metadata__] ++
              Enum.map(Lagrange.Engine.RoleOptions.concerns(), &{&1, []}) ++
              Enum.map(Lagrange.Engine.RoleOptions.model(), &{&1.name, nil})

  @type t :: %__MODULE__{}
end
