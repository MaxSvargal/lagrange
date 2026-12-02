defmodule LagrangeHost.HostObserveMoleculeTest do
  @moduledoc "`observability/FR-029`: a host with two products converges one observe agent, twice."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: :timer.minutes(30)

  @tag subject: "observability/FR-029"
  test "two products' agents become one machine unit with an --events per file, and a second converge changes nothing" do
    root = LagrangeHost.demo_root()
    config = LagrangeHost.load(root)

    with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "observe"),
         do: flunk("#{step} failed:\n#{out}")
  end
end
