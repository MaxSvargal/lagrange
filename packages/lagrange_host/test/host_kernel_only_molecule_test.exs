defmodule LagrangeHost.HostKernelOnlyMoleculeTest do
  @moduledoc "`deployment/FR-098/S1`: a product that registers no extension converges with the kernel's defaults, twice."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: :timer.minutes(90)

  describe "deployment/FR-098/S1" do
    @tag subject: "deployment/FR-098/S1"
    test "a kernel-only product converges twice to no change, with its serve, build and cutover accounts" do
      # The package's demo product root (`deployment/FR-226`).
      root = LagrangeHost.demo_root()
      config = LagrangeHost.load(root)

      with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "kernel_only"),
           do: flunk("#{step} failed:\n#{out}")
    end
  end
end
