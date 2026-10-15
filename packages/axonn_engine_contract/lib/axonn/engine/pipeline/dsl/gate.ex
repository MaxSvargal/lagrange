defmodule Axonn.Engine.Pipeline.Dsl.Gate do
  @moduledoc "A declared gate kind, its words, and who answers it."
  defstruct [
    :name,
    :label,
    :answer,
    :__spark_metadata__,
    description: "",
    shared?: false,
    produces: [],
    expires?: true,
    conversation: false,
    lanes: false
  ]

  @type t :: %__MODULE__{}
end
