defmodule LagrangeHost.HostProductsMoleculeTest do
  @moduledoc "`deployment/FR-094/S1`, `S4`, `S7`, `S8` and `deployment/FR-202/S8`: two products converged on one host, twice, with no ledger and no lock."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: :timer.minutes(90)

  describe "deployment/FR-094" do
    @tag subject: [
           "deployment/FR-094/S1",
           "deployment/FR-094/S4",
           "deployment/FR-094/S7",
           "deployment/FR-094/S8",
           "deployment/FR-202/S8"
         ]
    test "both products converge apart, a dropped product stops with its data kept, and a second converge changes nothing" do
      # The package's demo product root (`deployment/FR-226`).
      root = LagrangeHost.demo_root()
      config = LagrangeHost.load(root)

      with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "products"),
           do: flunk("#{step} failed:\n#{out}")
    end
  end
end
