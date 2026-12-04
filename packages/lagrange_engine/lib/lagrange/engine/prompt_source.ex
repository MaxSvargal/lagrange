defmodule Lagrange.Engine.PromptSource do
  @moduledoc """
  What the prompts read from the product (`agents/FR-392`,
  `platform/FR-036`), declared as its pipeline's `prompt module`. Every
  callback is optional: a product that declares no inputs for a role gives
  that role none, and one with no named methods or answer fields has none.
  `run` is the engine's run row.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Pipelines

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

  @doc """
  The named methods as prompt subjects: `root`, the first segment of each
  `<root>.<method>` subject and the profile subject they inherit from; the
  partials each one is sent; and each one's shipped identity and texts by
  call.
  """
  @callback method_subjects() :: %{
              root: String.t(),
              partials: [String.t()],
              shipped: %{
                String.t() => %{identity: String.t(), methods: %{String.t() => String.t()}}
              }
            }

  @doc """
  The prompt partials the product ships, by subject: the variables each may
  read, its shipped text and that text parsed. `partial.platform.preamble`
  is rendered with `pipeline` and `preamble_assigns/0`.
  """
  @callback partials() :: %{
              String.t() => %{
                variables: [atom()],
                source: String.t(),
                template: Lagrange.Engine.Prompt.Template.t()
              }
            }

  @doc "The values the platform preamble reads besides `pipeline`."
  @callback preamble_assigns() :: map()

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
                      method_subjects: 0,
                      partials: 0,
                      preamble_assigns: 0,
                      fields: 0,
                      said: 1,
                      links: 1
  @doc false
  @spec declared(module() | nil, atom()) :: [String.t()]
  def declared(seam, role), do: Pipelines.call(seam, :declared, [role], [])

  @doc false
  @spec inputs(module() | nil, atom(), map()) :: %{String.t() => term()}
  def inputs(seam, role, given), do: Pipelines.call(seam, :inputs, [role, given], %{})

  @doc false
  @spec measures(module() | nil, struct(), keyword()) :: map()
  def measures(seam, run, ash), do: Pipelines.call(seam, :measures, [run, ash], %{})

  @doc false
  @spec methods(module() | nil) :: [String.t()]
  def methods(seam), do: Pipelines.call(seam, :methods, [], [])

  @doc false
  @spec method_subjects(module() | nil) :: map()
  def method_subjects(seam), do: Pipelines.call(seam, :method_subjects, [], %{})

  @doc false
  @spec partials(module() | nil) :: map()
  def partials(seam), do: Pipelines.call(seam, :partials, [], %{})

  @doc false
  @spec preamble_assigns(module() | nil) :: map()
  def preamble_assigns(seam), do: Pipelines.call(seam, :preamble_assigns, [], %{})

  @doc false
  @spec fields(module() | nil) :: [String.t()]
  def fields(seam), do: Pipelines.call(seam, :fields, [], [])

  @doc false
  @spec said(module() | nil, map()) :: String.t()
  def said(seam, input), do: Pipelines.call(seam, :said, [input], "")

  @doc false
  @spec links(module() | nil, String.t()) :: [map()]
  def links(seam, text), do: Pipelines.call(seam, :links, [text], [])
end
