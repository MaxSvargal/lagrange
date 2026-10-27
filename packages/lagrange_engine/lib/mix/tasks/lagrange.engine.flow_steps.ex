defmodule Mix.Tasks.Lagrange.Engine.FlowSteps do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Registers each flow's step names and fails on one its flow dropped"

  @moduledoc """
  For each app of the project, joins every current step name of its flows to
  `priv/flow_steps.register`, and fails naming each registered name its flow
  no longer resolves (`agents/FR-544`):

      mix lagrange.engine.flow_steps
  """
  use Mix.Task

  alias Lagrange.Engine.Flow.StepRegister

  @impl Mix.Task
  def run(_argv) do
    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}

    case Enum.flat_map(apps, fn {app, path} -> app(app, path) end) do
      [] -> Mix.shell().info("flow_steps: clean")
      findings -> Mix.raise("flow steps report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp app(app, path) do
    _loaded = Application.load(app)
    modules = Application.spec(app, :modules) || []
    flows = StepRegister.flows(modules)
    register = Path.join(path, "priv/flow_steps.register")

    if flows == [] and not File.exists?(register) do
      []
    else
      rows = StepRegister.read(register)
      {joined, findings} = StepRegister.check(rows, flows, retired_flows(modules))
      if joined != rows or not File.exists?(register), do: StepRegister.write(register, joined)
      Enum.map(findings, &"  #{register}: #{&1}")
    end
  end

  defp retired_flows(modules) do
    for module <- modules,
        function_exported?(module, :retired_flows, 0),
        flow <- module.retired_flows(),
        do: flow
  end
end
