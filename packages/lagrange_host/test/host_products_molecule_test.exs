defmodule LagrangeHost.HostProductsMoleculeTest do
  @moduledoc "`deployment/FR-094/S1`, `S4`, `S7`, `S8`: two products converged on one host, twice."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(90)

  describe "deployment/FR-094" do
    @tag subject: [
           "deployment/FR-094/S1",
           "deployment/FR-094/S4",
           "deployment/FR-094/S7",
           "deployment/FR-094/S8"
         ]
    test "both products converge apart, a dropped product stops with its data kept, and a second converge changes nothing",
         %{tmp_dir: root} do
      File.mkdir_p!(Path.join(root, "ops/ansible"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "axonn"}))

      File.cp!(
        Path.join(LagrangeHost.priv(), "ansible/tools.pin"),
        Path.join(root, "ops/ansible/tools.pin")
      )

      config = LagrangeHost.load(root)

      with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "products"),
           do: flunk("#{step} failed:\n#{out}")
    end
  end
end
