defmodule Axonn.Engine.Pipeline.Dsl.Gate do
  @moduledoc """
  A declared gate kind, its words, who answers it, and what it asks
  (`agents/FR-453`).
  """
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
    lanes: false,
    inputs: [],
    choices: [],
    actions: []
  ]

  @type t :: %__MODULE__{}
end
