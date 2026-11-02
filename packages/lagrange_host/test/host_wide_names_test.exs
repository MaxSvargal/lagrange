defmodule LagrangeHost.HostWideNamesTest do
  @moduledoc "`deployment/FR-093/S3`: the host-wide rename converges to one set of units, twice."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag :tmp_dir
  @moduletag timeout: :timer.minutes(30)

  describe "deployment/FR-093/S3" do
    @describetag scenario: "deployment/FR-093/S3"

    @tag subject: "deployment/FR-093/S3"
    test "the old units go, the old script names link, and a second converge changes nothing",
         %{tmp_dir: root} do
      File.mkdir_p!(Path.join(root, "ops/ansible"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "axonn"}))

      File.cp!(
        Path.join(LagrangeHost.priv(), "ansible/tools.pin"),
        Path.join(root, "ops/ansible/tools.pin")
      )

      config = LagrangeHost.load(root)

      assert :ok =
               LagrangeHost.DockerDisk.one_at_a_time(fn ->
                 LagrangeHost.Molecule.run(config, root, "names")
               end)
    end
  end
end
