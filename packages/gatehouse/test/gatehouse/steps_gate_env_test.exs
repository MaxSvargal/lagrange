defmodule Gatehouse.StepsGateEnvTest do
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "Gatehouse.Steps.step/1"
  test "deps.unlock checks the lock in the gate's environment, not dev", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "mix.exs"), """
    if Mix.env() != :test, do: raise("loaded in \#{Mix.env()}")

    defmodule EnvProbe.MixProject do
      use Mix.Project
      def project, do: [app: :env_probe, version: "0.1.0", deps: []]
    end
    """)

    step = Gatehouse.Steps.step(:"deps.unlock")

    ExUnit.CaptureIO.capture_io(fn ->
      Gatehouse.Config.with_override(:root, dir, fn -> step.run.([]) end)
    end)
  end
end
