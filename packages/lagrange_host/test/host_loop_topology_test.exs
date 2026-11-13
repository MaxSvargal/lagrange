defmodule LagrangeHost.HostLoopTopologyTest do
  @moduledoc "`testing/FR-1189`: the topology suite's container variant, the loop_host scenario with its topology checks."

  use ExUnit.Case, async: true

  @switch System.get_env("LAGRANGE_TOPOLOGY_CONTAINER") in ["1", "true"]

  @moduletag :topology_container
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(90)
  @moduletag skip: if(@switch, do: false, else: "LAGRANGE_TOPOLOGY_CONTAINER is not set")

  @tag subject: "testing/FR-1189/S1"
  test "on a converged loop host green is main or behind it and the owner's clone holds no local commit",
       %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "ops/ansible/inventory"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{kind: :loop_host}))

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

    with {:error, step, out} <-
           LagrangeHost.Molecule.run(LagrangeHost.load(root), root, "loop_host"),
         do: flunk("#{step} failed:\n#{out}")
  end
end
