defmodule Lagrange.Engine.Pipeline.Dsl.Artifact do
  @moduledoc "A declared artifact type: how it is stored and the hooks that read it (`engine/FR-399`)."
  @moduledoc tier: :internal
  defstruct [
    :name,
    :label,
    :reason,
    :extract,
    :cast,
    :preview,
    :diff,
    :fingerprint,
    :__spark_metadata__,
    reuse: :never,
    description: "",
    stored: :inline,
    supplied: false,
    durable: false,
    retired?: false
  ]

  @type stored :: :inline | :object | {:record, module()} | :unrecorded
  @type t :: %__MODULE__{name: atom(), stored: stored(), reuse: :never | :by_key}
end
