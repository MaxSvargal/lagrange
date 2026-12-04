defmodule Lagrange.Engine.Tool do
  @moduledoc """
  A product's tool: a stage body that turns consumed artifacts into produced
  ones with no model (`engine/FR-414`, `agents/FR-415`). The optional
  `definition/1` and `call/3` are its MCP half, served to a model call by
  the engine's MCP server.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Tool.Context

  @callback executor_id() :: atom()
  @callback version() :: String.t()
  @callback timeout() :: pos_integer()
  @callback run(consumed :: %{atom() => term()}, Context.t()) ::
              {:ok, %{atom() => term()}} | {:failed, atom(), term()}

  @doc "Whether the products depend only on the consumed artifacts and `version/0`; default `true`."
  @callback deterministic?() :: boolean()

  @callback estimate(map(), Context.t()) ::
              {:ok, %{cost_usd: struct(), duration_ms: pos_integer(), basis: atom()}}
              | :unknown

  @doc false
  @spec estimate(module(), map(), Context.t() | struct()) :: term()
  def estimate(module, inputs, context),
    do: Lagrange.Engine.Pipelines.call(module, :estimate, [inputs, context], :unknown)

  @doc "The request fields that name this run rather than the call; default `[]`."
  @callback run_scoped() :: [atom()]

  @callback definition(map()) :: map()
  @callback call(map(), map(), keyword()) :: term()

  @optional_callbacks deterministic?: 0,
                      estimate: 2,
                      run_scoped: 0,
                      definition: 1,
                      call: 3

  @doc "Whether `module` declares `@behaviour Lagrange.Engine.Tool`."
  @spec tool?(module()) :: boolean()
  def tool?(module) when is_atom(module) do
    Code.ensure_loaded?(module) and __MODULE__ in behaviours(module)
  end

  def tool?(_other), do: false

  defp behaviours(module),
    do: module.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

  @doc "The tool's `deterministic?/0`, or `true` when it does not define one."
  @spec deterministic?(module()) :: boolean()
  def deterministic?(module) do
    Code.ensure_loaded(module)
    if function_exported?(module, :deterministic?, 0), do: module.deterministic?(), else: true
  end

  @doc "The tool's `run_scoped/0`, or `[]` when it does not define one."
  @spec run_scoped(module()) :: [atom()]
  def run_scoped(module) do
    Code.ensure_loaded(module)
    if function_exported?(module, :run_scoped, 0), do: module.run_scoped(), else: []
  end
end
