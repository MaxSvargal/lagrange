defmodule Axonn.Engine.PromptSource do
  @moduledoc """
  What the prompts read from the product (`agents/FR-392`,
  `platform/FR-036`), declared as its pipeline's `prompt module`. Every
  callback is optional: a product that declares no inputs for a role gives
  that role none, and one with no named methods or answer fields has none.
  `run` is the engine's run row.
  """

  @doc "The names of the inputs a stage of `role` is given from the product."
  @callback declared(role :: atom()) :: [String.t()]

  @doc """
  The values of the inputs `role` declares, as one map, from what the engine
  holds when the stage is created: `%{run: run, ash: keyword()}`.
  """
  @callback inputs(role :: atom(), given :: map()) :: %{String.t() => term()}

  @doc "The run's size facts a plan is read against, by name."
  @callback measures(run :: struct(), ash :: keyword()) :: %{String.t() => non_neg_integer()}

  @doc "The named methods the product registers, each a prompt subject under its name."
  @callback methods() :: [String.t()]

  @doc "A named method, `mode`, composed with the shared text the product holds for every method."
  @callback compose_method(mode :: String.t(), shared :: String.t() | nil) :: String.t()

  @doc "The fields a person's answer settles, in the order they are asked."
  @callback fields() :: [String.t()]

  @doc "What the person said in a stage's `input`, as one text."
  @callback said(input :: map()) :: String.t()

  @doc "The links written in `text`, each a map with a `\"url\"`."
  @callback links(text :: String.t()) :: [map()]

  @optional_callbacks declared: 1,
                      inputs: 2,
                      measures: 2,
                      methods: 0,
                      compose_method: 2,
                      fields: 0,
                      said: 1,
                      links: 1
end
