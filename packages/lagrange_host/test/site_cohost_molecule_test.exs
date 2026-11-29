defmodule LagrangeHost.SiteCohostMoleculeTest do
  @moduledoc "`deployment/FR-285`: a generated site whose owner names a guest converges twice and leaves the drift check nothing."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(90)

  @fixture Path.expand("fixtures/site_cohost", __DIR__)
  @services Path.expand("../../../services.env", __DIR__)

  @tag scenario: "deployment/FR-285/S1"
  test "an owner naming a guest converges, converges again to no change, and has no drift",
       %{tmp_dir: root} do
    ansible = Path.join(root, "ops/ansible")
    File.mkdir_p!(ansible)
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    for file <- ~w(tools.pin requirements.yml),
        do: File.cp!(Path.join(LagrangeHost.priv(), "ansible/#{file}"), Path.join(ansible, file))

    File.cp_r!(Path.join(@fixture, "molecule"), Path.join(ansible, "molecule"))
    File.cp_r!(Path.join(@fixture, "group_vars"), Path.join(ansible, "group_vars"))
    File.cp_r!(Path.join(@fixture, "templates"), Path.join(ansible, "templates"))
    File.cp_r!(Path.join(@fixture, "caddy"), Path.join(root, "ops/caddy"))
    File.cp!(Path.expand("../../../mise.toml", __DIR__), Path.join(root, "mise.toml"))

    File.cp!(
      Path.join(LagrangeHost.package_roles(), "drift/files/product-drift-summarize"),
      Path.join(ansible, "molecule/site_cohost/drift-summarize")
    )

    File.mkdir_p!(Path.join(root, "deps/lagrange"))
    File.cp!(@services, Path.join(root, "deps/lagrange/services.env"))
    {_, 0} = System.cmd("git", ["init", "-b", "main", "--quiet", root])
    config = LagrangeHost.load(root)
    pins = LagrangeHost.Playbook.pins(File.read!(@services))
    dirs = LagrangeHost.Playbook.package_dirs()

    LagrangeHost.Playbook.write(
      ansible,
      LagrangeHost.Playbook.derive(config, root, [], dirs, pins)
    )

    with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "site_cohost"),
         do: flunk("#{step} failed:\n#{tail(out)}")
  end

  defp tail(out) when byte_size(out) > 20_000,
    do: "...\n" <> binary_part(out, byte_size(out) - 20_000, 20_000)

  defp tail(out), do: out
end
