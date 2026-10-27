defmodule Lagrange.Engine.Pipeline.Dsl.RetiredStage do
  @moduledoc "A stage a pipeline no longer declares, read as the stage that replaced it (`agents/FR-395`)."
  @moduledoc tier: :internal
  defstruct [:name, :reads_as, :label, :__spark_metadata__, description: ""]

  @type t :: %__MODULE__{}
end
