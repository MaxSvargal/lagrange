defmodule LagrangeHost.HostCohostMoleculeTest do
  @moduledoc "`deployment/FR-202`, `deployment/FR-206`, `deployment/FR-209`: an owner and a guest converged from separate role trees."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: :timer.minutes(90)

  describe "deployment/FR-202 and deployment/FR-206" do
    @tag subject: [
           "deployment/FR-202/S1",
           "deployment/FR-202/S2",
           "deployment/FR-202/S11",
           "deployment/FR-202/S12",
           "deployment/FR-205/S4",
           "deployment/FR-206/S1",
           "deployment/FR-206/S2",
           "deployment/FR-206/S3",
           "deployment/FR-206/S4",
           "deployment/FR-206/S8",
           "deployment/FR-209/S1",
           "deployment/FR-209/S2",
           "deployment/FR-209/S5",
           "deployment/FR-216/S2"
         ]
    test "each step runs from its own tree and leaves the owner serving" do
      # The package's demo product root (`deployment/FR-226`).
      root = LagrangeHost.demo_root()
      config = LagrangeHost.load(root)

      with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "cohost"),
           do: flunk("#{step} failed:\n#{out}")
    end
  end
end
