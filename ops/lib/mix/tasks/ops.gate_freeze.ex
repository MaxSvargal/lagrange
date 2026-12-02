defmodule Mix.Tasks.Ops.GateFreeze do
  @shortdoc "Fails when the gate step list drifts or a step lands during the freeze"

  @moduledoc """
  The step freeze of `verification/FR-1175` (`Ops.GateFreeze`), from the
  repository root:

      mix ops.gate_freeze            # fails on a finding
      mix ops.gate_freeze --write    # writes ops/baselines/gate_steps.tsv from Ops.Gates
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    root = File.cwd!()

    if "--write" in argv do
      File.write!(
        Path.join(root, Ops.GateFreeze.path()),
        Ops.GateFreeze.render(Ops.GateFreeze.listed())
      )
    else
      case Ops.GateFreeze.findings(root, Ops.GateFreeze.listed()) do
        [] -> Mix.shell().info("gate_freeze: #{Ops.GateFreeze.path()} matches Ops.Gates")
        findings -> Mix.raise("gate_freeze:\n  " <> Enum.join(findings, "\n  "))
      end
    end
  end
end
