defmodule Mix.Tasks.Lagrange.Engine.Test.Coverage do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Runs the tests and lists the pipeline declarations no run reached"

  @moduledoc """
  Runs `mix test` with `Lagrange.Engine.Test.CoverageFormatter` beside the
  CLI formatter and prints, per pipeline, the stages, checks, gates and
  artifact types no run driven by `Lagrange.Engine.Test` reached
  (`engine/FR-597`, `engine/FR-448`):

      mix lagrange.engine.test.coverage [--pipeline <module>]... [test args]

  A `--pipeline` is printed even when no run of it was driven.
  """
  use Mix.Task

  @variable "LAGRANGE_ENGINE_TEST_COVERAGE"
  @formatters [
    "--formatter",
    "Lagrange.Engine.Test.CoverageFormatter",
    "--formatter",
    "ExUnit.CLIFormatter"
  ]

  @impl Mix.Task
  def run(args) do
    {env, test_args} = plan(args)
    System.put_env(env)
    Mix.Task.run("test", test_args)
  end

  @doc false
  @spec plan([String.t()]) :: {%{String.t() => String.t()}, [String.t()]}
  def plan(args) do
    {pipelines, rest} = split(args, [], [])
    {%{@variable => Enum.join(pipelines, ",")}, @formatters ++ rest}
  end

  defp split(["--pipeline", name | args], pipelines, rest),
    do: split(args, [name | pipelines], rest)

  defp split([arg | args], pipelines, rest), do: split(args, pipelines, [arg | rest])
  defp split([], pipelines, rest), do: {Enum.reverse(pipelines), Enum.reverse(rest)}
end
