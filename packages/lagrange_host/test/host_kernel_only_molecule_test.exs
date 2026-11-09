defmodule LagrangeHost.HostKernelOnlyMoleculeTest do
  @moduledoc "`deployment/FR-098/S1`: a product that registers no extension converges with the kernel's defaults, twice."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(90)

  describe "deployment/FR-098/S1" do
    @tag subject: "deployment/FR-098/S1"
    test "a kernel-only product converges twice to no change, with its serve, build and cutover accounts",
         %{tmp_dir: root} do
      File.mkdir_p!(Path.join(root, "ops/ansible"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "reels"}))

      File.cp!(
        Path.join(LagrangeHost.priv(), "ansible/tools.pin"),
        Path.join(root, "ops/ansible/tools.pin")
      )

      config = LagrangeHost.load(root)

      with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "kernel_only"),
           do: flunk("#{step} failed:\n#{out}")
    end
  end
end
