defmodule Axonn.Engine.PromptSource do
  @moduledoc """
  What the prompts read from the product (`agents/FR-392`), declared as its
  pipeline's `prompt module`. Every callback is optional: a product without
  lanes has none, a lane method is sent as written, and a product that
  reads no brief has no fields, words, links or pages. A callback handed a
  run receives the engine's run struct.
  """

  @doc "The lane methods the product registers, each a prompt subject `lane.<name>`."
  @callback lanes() :: [String.t()]

  @doc "A lane's method, `mode`, composed with the shared `environment` text."
  @callback compose_method(mode :: String.t(), environment :: String.t() | nil) :: String.t()

  @doc "The fields a brief settles, in the order they are asked."
  @callback brief_fields() :: [String.t()]

  @doc "What the person said in a stage's `input`, as one text."
  @callback said(input :: map()) :: String.t()

  @doc "The links written in `text`, each a map with a `\"url\"`."
  @callback links(text :: String.t()) :: [map()]

  @doc "The pages of the run's application the roles are told about."
  @callback pages(run :: struct()) :: [map()]

  @doc "How many items the run's plan holds that the person kept."
  @callback plan_items(run :: struct(), ash :: keyword()) :: non_neg_integer()

  @doc "The acceptance notes a judging stage of the run checks."
  @callback acceptance(run :: struct(), ash :: keyword()) :: [map()]

  @optional_callbacks lanes: 0,
                      compose_method: 2,
                      brief_fields: 0,
                      said: 1,
                      links: 1,
                      pages: 1,
                      plan_items: 2,
                      acceptance: 2
end
