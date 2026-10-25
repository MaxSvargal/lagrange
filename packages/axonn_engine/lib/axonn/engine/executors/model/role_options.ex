defmodule Axonn.Engine.Executors.Model.RoleOptions do
  @moduledoc """
  The model executor's options for one role (`agents/FR-461`), grouped by
  concern (`agents/FR-472`). A flat option's field is set only to be
  refused; `Axonn.Engine.Executors.Model.Info` reads the grouped ones.
  """
  @moduledoc tier: :internal
  defstruct [:role, :__spark_metadata__] ++
              Enum.map(Axonn.Engine.RoleOptions.concerns(), &{&1, []}) ++
              Enum.map(Axonn.Engine.RoleOptions.model(), &{&1.name, nil})

  @type t :: %__MODULE__{}
end
