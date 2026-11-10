defmodule LagrangeHost.PlaybookPinsTest do
  @moduledoc "`deployment/FR-053`: the framework's `services.env` is the pin, a product's file holds overrides."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  defp converge(root) do
    File.write!(
      Path.join(root, "ops/host.exs") |> tap(&File.mkdir_p!(Path.dirname(&1))),
      inspect(%{release: "demo"})
    )

    framework = Path.join(root, "framework/services.env")
    File.mkdir_p!(Path.dirname(framework))

    File.write!(
      framework,
      "# pins\nLAGRANGE_POSTGRES_VERSION=18.6\nLAGRANGE_CADDY_VERSION=2.10\n"
    )

    vars =
      LagrangeHost.Playbook.derive(
        LagrangeHost.load(root),
        root,
        [],
        LagrangeHost.Playbook.package_dirs(),
        LagrangeHost.Playbook.pins(File.read!(framework))
      )["group_vars/all/extensions.yml"]

    File.write!(Path.join(root, "vars.yml"), vars)

    File.write!(Path.join(root, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars_files: [vars.yml]
      tasks:
        - ansible.builtin.debug:
            msg: "postgres={{ lagrange_postgres_version }} caddy={{ lagrange_caddy_version }}"
    """)

    LagrangeHost.LocalPlay.cmd(
      [
        "--from",
        "ansible-core==#{ansible_core()}",
        "ansible-playbook",
        "-i",
        "localhost,",
        "play.yml"
      ],
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"LAGRANGE_SERVICES_FILE", framework},
        {"LAGRANGE_REPO_ROOT", root}
      ]
    )
  end

  @tag scenario: "deployment/FR-053/S1"
  test "a product without services.env converges on the framework's pins", %{tmp_dir: root} do
    {out, 0} = converge(root)
    assert out =~ "postgres=18.6 caddy=2.10"
  end

  @tag scenario: "deployment/FR-053/S2"
  test "a product's services.env overrides only the pins it names", %{tmp_dir: root} do
    File.write!(Path.join(root, "services.env"), "LAGRANGE_CADDY_VERSION=2.11\n")

    {out, 0} = converge(root)
    assert out =~ "postgres=18.6 caddy=2.11"
  end

  @tag subject: "LagrangeHost.Playbook/reads-a-pin-with-trailing-blanks"
  test "a product pin with trailing blanks overrides as the framework's readers read it", %{
    tmp_dir: root
  } do
    File.write!(Path.join(root, "services.env"), "LAGRANGE_CADDY_VERSION=2.11 \t\n# held\n")

    {out, 0} = converge(root)
    assert out =~ "postgres=18.6 caddy=2.11\""
  end
end
