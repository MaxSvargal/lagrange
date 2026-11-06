defmodule LagrangeHost.HostCohostMoleculeTest do
  @moduledoc "`deployment/FR-202`, `deployment/FR-206`, `deployment/FR-209`: an owner and a guest converged from separate role trees."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(90)

  describe "deployment/FR-202 and deployment/FR-206" do
    @tag subject: [
           "deployment/FR-202/S1",
           "deployment/FR-202/S2",
           "deployment/FR-202/S11",
           "deployment/FR-202/S12",
           "deployment/FR-206/S1",
           "deployment/FR-206/S2",
           "deployment/FR-206/S3",
           "deployment/FR-206/S4",
           "deployment/FR-206/S8",
           "deployment/FR-209/S1",
           "deployment/FR-209/S2"
         ]
    test "each step runs from its own tree and leaves the owner serving", %{tmp_dir: root} do
      File.mkdir_p!(Path.join(root, "ops/ansible"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

      for file <- ~w(tools.pin requirements.yml) do
        File.cp!(
          Path.join(LagrangeHost.priv(), "ansible/#{file}"),
          Path.join(root, "ops/ansible/#{file}")
        )
      end

      config = LagrangeHost.load(root)

      with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "cohost"),
           do: flunk("#{step} failed:\n#{out}")
    end
  end
end
