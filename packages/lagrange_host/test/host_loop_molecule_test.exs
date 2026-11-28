defmodule LagrangeHost.HostLoopMoleculeTest do
  @moduledoc "`deployment/FR-247` to `deployment/FR-252`: a loop host converged on a clean Ubuntu 24.04 container, then the PostgreSQL adoption cases."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(90)

  defp run(root, scenario) do
    File.mkdir_p!(Path.join(root, "ops/ansible"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{kind: :loop_host}))
    File.mkdir_p!(Path.join(root, "ops/ansible/inventory"))

    File.write!(
      Path.join(root, "ops/ansible/inventory/hosts.yml"),
      "all:\n  vars:\n    lagrange_loop_owner:\n      name: dev1\n"
    )

    for file <- ~w(tools.pin requirements.yml) do
      File.cp!(
        Path.join(LagrangeHost.priv(), "ansible/#{file}"),
        Path.join(root, "ops/ansible/#{file}")
      )
    end

    File.mkdir_p!(Path.join(root, "deps/lagrange"))

    File.cp!(
      Path.expand("../../../services.env", __DIR__),
      Path.join(root, "deps/lagrange/services.env")
    )

    config = LagrangeHost.load(root)

    with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, scenario),
         do: flunk("#{step} failed:\n#{out}")
  end

  describe "the loop_host scenario" do
    @tag subject: [
           "deployment/FR-247/S1",
           "deployment/FR-248/S1",
           "deployment/FR-249/S2",
           "deployment/FR-249/S3",
           "deployment/FR-250/S1",
           "deployment/FR-250/S2",
           "deployment/FR-250/S3",
           "deployment/FR-250/S4",
           "deployment/FR-252/S1",
           "deployment/FR-252/S3",
           "deployment/FR-345/S1",
           "deployment/FR-345/S2",
           "deployment/FR-346/S1",
           "deployment/FR-357/S1",
           "deployment/FR-357/S2",
           "deployment/FR-357/S3",
           "deployment/FR-357/S4",
           "deployment/FR-357/S5",
           "deployment/FR-404/S1",
           "deployment/FR-404/S2",
           "deployment/FR-404/S3",
           "deployment/FR-404/S5",
           "deployment/FR-415/S2"
         ]
    @tag scenario: "deployment/FR-1525/S1"
    test "a clean host converges, then to no change, and every account works", %{tmp_dir: root} do
      run(root, "loop_host")
    end
  end

  describe "the loop_host_adopt scenario" do
    @tag subject: ["deployment/FR-249/S1", "deployment/FR-249/S4"]
    test "an older cluster is upgraded beside itself, and a cluster on the pinned major is adopted",
         %{tmp_dir: root} do
      run(root, "loop_host_adopt")
    end
  end
end
