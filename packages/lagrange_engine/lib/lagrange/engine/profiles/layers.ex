defmodule Lagrange.Engine.Profiles.Layers do
  @moduledoc """
  The profile layers, lowest first: the engine's own and every layer a
  registered pipeline declares after the one it names (`agents/FR-275`,
  `engine/FR-428`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Pipelines

  @engine [
    global: :operator,
    route: :operator,
    plan: :operator,
    tenant: :operator,
    escalated: :run,
    arm: :operator,
    person: :run
  ]

  @doc "Every layer with its scope, lowest first."
  @spec ordered() :: keyword(atom())
  def ordered, do: Pipelines.layer_order()

  @doc "The engine's layers with `declared` placed each after the one it names."
  @spec order([Lagrange.Engine.Pipeline.Dsl.Layer.t()]) :: keyword(atom())
  def order(declared) do
    Enum.reduce(declared, @engine, fn layer, layers ->
      entry = {layer.name, layer.scope}

      case Enum.find_index(layers, &(elem(&1, 0) == layer.after)) do
        nil ->
          layers ++ [entry]

        index ->
          {before, rest} = Enum.split(layers, index + 1)
          before ++ [entry | rest]
      end
    end)
  end

  @doc "Every layer's name, lowest first."
  @spec names() :: [atom()]
  def names, do: Keyword.keys(ordered())

  @doc "The layers the engine writes for one run."
  @spec run_scoped() :: [atom()]
  def run_scoped, do: for({name, :run} <- ordered(), do: name)
end
