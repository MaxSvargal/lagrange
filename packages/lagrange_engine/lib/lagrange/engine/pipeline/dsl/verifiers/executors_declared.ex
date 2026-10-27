defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.ExecutorsDeclared do
  @moduledoc """
  Every stage's executor resolves and every declared tool is a tool
  (`engine/FR-414`): a stage names a declared tool, the tool's module
  implements `Lagrange.Engine.Tool` with `run/2`, a tool stage carries no
  model-only option, and an `mcp true` tool has its MCP half.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Tool
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    tools = Verifier.get_entities(dsl, [:tools])
    declared = Map.new(tools, &{&1.name, &1})

    stage_errors =
      for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]),
          error <- stage(dsl, stage, declared),
          do: error

    tool_errors = for %Tool{} = tool <- tools, error <- tool(dsl, tool, mode), do: error

    stage_errors ++ tool_errors
  end

  defp stage(_dsl, %StageEntity{executor: :model}, _declared), do: []

  defp stage(dsl, %StageEntity{executor: {:tool, name}} = stage, declared) when is_atom(name) do
    path = [:pipeline, :stage, stage.role]
    named = Support.name({stage.role, stage.pass})

    undeclared =
      if Map.has_key?(declared, name),
        do: [],
        else: [Support.error(dsl, path, "stage #{named}: tool #{inspect(name)} is not declared")]

    model_only =
      for {option, set?} <- [reply: stage.reply != :text, asks: stage.asks != nil], set? do
        Support.error(
          dsl,
          path,
          "stage #{named}: #{option} is a model stage's option, and a tool stage has no model"
        )
      end

    undeclared ++ model_only
  end

  defp stage(dsl, %StageEntity{executor: other} = stage, _declared) do
    [
      Support.error(
        dsl,
        [:pipeline, :stage, stage.role],
        "stage #{Support.name({stage.role, stage.pass})}: executor #{inspect(other)} " <>
          "is neither :model nor {:tool, name}"
      )
    ]
  end

  defp tool(dsl, %Tool{name: name, implementation: module, mcp: mcp}, mode) do
    path = [:tools, :tool, name]

    case Support.available(module, mode) do
      :unknown ->
        []

      :no ->
        [Support.error(dsl, path, "tool #{inspect(name)}: #{inspect(module)} does not exist")]

      :yes ->
        cond do
          not Lagrange.Engine.Tool.tool?(module) ->
            [
              Support.error(
                dsl,
                path,
                "tool #{inspect(name)}: #{inspect(module)} does not implement Lagrange.Engine.Tool"
              )
            ]

          not function_exported?(module, :run, 2) ->
            [
              Support.error(
                dsl,
                path,
                "tool #{inspect(name)}: #{inspect(module)} exports no run/2"
              )
            ]

          mcp and
              not (function_exported?(module, :definition, 1) and
                       function_exported?(module, :call, 3)) ->
            [
              Support.error(
                dsl,
                path,
                "tool #{inspect(name)}: an mcp tool needs definition/1 and call/3, " <>
                  "which #{inspect(module)} does not export"
              )
            ]

          true ->
            []
        end
    end
  end
end
