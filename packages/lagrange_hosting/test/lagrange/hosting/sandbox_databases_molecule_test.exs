defmodule Lagrange.Hosting.SandboxDatabasesMoleculeTest do
  @moduledoc "`deployment/FR-218`: the `sandbox_databases` Molecule scenario on a systemd container."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(30)

  @tag subject: [
         "deployment/FR-218/S1/molecule-converge",
         "deployment/FR-218/S2/molecule-converge"
       ]
  test "a converge repairs the provisioner and lookup logins, and a second changes nothing",
       %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "ops/ansible"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    File.cp!(
      Path.join(LagrangeHost.priv(), "ansible/tools.pin"),
      Path.join(root, "ops/ansible/tools.pin")
    )

    config = LagrangeHost.load(root)

    with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "sandbox_databases"),
         do: flunk("#{step} failed:\n#{out}")
  end
end
