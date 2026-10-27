defmodule Lagrange.Engine.Pipeline.Dsl.Gate do
  @moduledoc """
  A declared gate kind, its words, who answers it, and what it asks
  (`agents/FR-453`).
  """
  @moduledoc tier: :internal
  defstruct [
    :name,
    :label,
    :answer,
    :as,
    :render,
    :__spark_metadata__,
    description: "",
    shared?: false,
    produces: [],
    expires?: true,
    conversation: false,
    map: false,
    inputs: [],
    choices: [],
    actions: []
  ]

  @type t :: %__MODULE__{}
end
