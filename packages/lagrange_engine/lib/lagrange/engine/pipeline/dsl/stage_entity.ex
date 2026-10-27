defmodule Lagrange.Engine.Pipeline.Dsl.StageEntity do
  @moduledoc "A `stage` as declared, before the section's preflight joins it."
  @moduledoc tier: :internal
  defstruct [
    :role,
    :pass,
    :next,
    :gate,
    :asks,
    :guard,
    :opener,
    :salvage,
    :implementation,
    :ladder,
    :__spark_metadata__,
    reply: :text,
    executor: :model,
    after: [],
    preconditions: [],
    consumes: [],
    produces: [],
    proposes: [],
    preflight: [],
    effects: []
  ]

  @type t :: %__MODULE__{}
end
