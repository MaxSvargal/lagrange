defmodule LagrangeHost.HostScenariosAffectedTest do
  @moduledoc "`testing/FR-1005`: `mix host.scenarios affected RANGE` names the scenarios whose converged roles a git range changes."

  # Sync: the task reads the working directory, so each test changes into its own product root.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  # protects: a diff of one role file reruns the scenarios that converge that role, no more and no fewer
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    ansible = Path.join(root, "ops/ansible")
    File.write!(Path.join(root, ".keep"), "")
    put(root, "ops/host.exs", inspect(%{release: "demo"}))
    put(root, "ops/ansible/tools.pin", "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n")
    put(root, "ops/ansible/group_vars/all/main.yml", "lagrange_x: 1\n")

    for role <- ~w(fx_solo fx_shared fx_outer fx_inner fx_included) do
      put(
        root,
        "ops/ansible/roles/#{role}/tasks/main.yml",
        "- name: #{role}\n  ansible.builtin.ping:\n"
      )
    end

    put(root, "ops/ansible/roles/fx_included/templates/unit.j2", "unit\n")
    put(root, "ops/ansible/roles/fx_outer/meta/main.yml", "dependencies:\n  - role: fx_inner\n")

    scenario(root, "fx_alpha", "- hosts: all\n  roles:\n    - fx_solo\n    - fx_shared\n")
    scenario(root, "fx_beta", "- hosts: all\n  roles:\n    - role: fx_outer\n    - fx_shared\n")

    scenario(root, "fx_gamma", """
    - hosts: all
      tasks:
        - name: By include only
          ansible.builtin.include_role:
            name: fx_included
    """)

    git(root, ["init", "-b", "main", "-q"])
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", "base"])
    %{root: root, ansible: ansible}
  end

  defp put(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp scenario(root, name, converge),
    do: put(root, "ops/ansible/molecule/#{name}/converge.yml", converge)

  defp git(root, args) do
    identity = [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.test",
      "-c",
      "commit.gpgsign=false"
    ]

    {_, 0} = System.cmd("git", identity ++ args, cd: root, stderr_to_stdout: true)
  end

  # Commits `rel` changed and names the fixture scenarios of the one-commit range. The package's own
  # scenarios list too, and `default` names its role by a template, so it reaches every role.
  defp affected(root, rel),
    do: root |> everything(rel) |> Enum.filter(&String.starts_with?(&1, "fx_"))

  defp everything(root, rel) do
    File.write!(Path.join(root, rel), File.read!(Path.join(root, rel)) <> "# changed\n")
    git(root, ["commit", "-q", "-am", "change"])

    out =
      capture_io(fn ->
        File.cd!(root, fn -> Mix.Tasks.Host.Scenarios.run(["affected", "HEAD~1..HEAD"]) end)
      end)

    String.split(out, "\n", trim: true)
  end

  @tag scenario: "testing/FR-1005/S1"
  test "testing/FR-1005/S1 a role one scenario converges names that scenario", %{root: root} do
    assert ["fx_alpha"] == affected(root, "ops/ansible/roles/fx_solo/tasks/main.yml")
  end

  @tag scenario: "testing/FR-1005/S1"
  test "testing/FR-1005/S1 a role two scenarios converge names both", %{root: root} do
    assert ["fx_alpha", "fx_beta"] == affected(root, "ops/ansible/roles/fx_shared/tasks/main.yml")
  end

  @tag scenario: "testing/FR-1005/S2"
  test "testing/FR-1005/S2 a role listed in meta/main.yml names the scenario of the depending role",
       %{
         root: root
       } do
    assert ["fx_beta"] == affected(root, "ops/ansible/roles/fx_inner/tasks/main.yml")
  end

  @tag scenario: "testing/FR-1005/S2"
  test "testing/FR-1005/S2 a template of a role reached by include_role alone is reached", %{
    root: root
  } do
    assert ["fx_gamma"] == affected(root, "ops/ansible/roles/fx_included/templates/unit.j2")
  end

  @tag scenario: "testing/FR-1005/S3"
  test "testing/FR-1005/S3 a file under group_vars names every scenario", %{root: root} do
    config = LagrangeHost.load(root)
    names = everything(root, "ops/ansible/group_vars/all/main.yml")

    assert names == LagrangeHost.Molecule.scenarios(config, root)
    assert ~w(fx_alpha fx_beta fx_gamma) -- names == []
  end

  test "a file of a scenario's own folder names that scenario alone", %{root: root} do
    assert ["fx_gamma"] == affected(root, "ops/ansible/molecule/fx_gamma/converge.yml")
  end

  test "a role named by a template reaches every role", %{root: root, ansible: ansible} do
    scenario(root, "fx_delta", """
    - hosts: all
      roles:
        - role: "{{ lookup('env', 'LAGRANGE_ROLE') }}"
    """)

    config = LagrangeHost.load(root)
    reached = LagrangeHost.Molecule.reaches(config, root, "fx_delta")

    for role <- ~w(fx_solo fx_outer fx_inner),
        do: assert(Path.join([ansible, "roles", role]) in reached)
  end

  test "a part a roles.exs registers for a kind is reached through the role that includes the kind",
       %{
         root: root,
         ansible: ansible
       } do
    put(root, "ops/ansible/roles/roles.exs", inspect(%{parts: %{"fx_kind" => ["fx_part"]}}))
    put(root, "ops/ansible/roles/fx_part/tasks/main.yml", "- ansible.builtin.ping:\n")

    put(root, "ops/ansible/roles/fx_hub/tasks/main.yml", """
    - name: The parts
      ansible.builtin.include_role:
        name: "{{ item }}"
      loop: "{{ lagrange_role_parts.fx_kind | default([]) }}"
    """)

    scenario(root, "fx_zeta", "- hosts: all\n  roles:\n    - fx_hub\n")
    config = LagrangeHost.load(root)
    reached = LagrangeHost.Molecule.reaches(config, root, "fx_zeta")

    assert Enum.sort(reached) == [
             Path.join(ansible, "roles/fx_hub"),
             Path.join(ansible, "roles/fx_part")
           ]
  end

  test "with no product config a package role names the package scenarios that converge it", %{
    root: root
  } do
    role = Path.expand("../priv/ansible/roles/toolchain/tasks/main.yml", __DIR__)
    names = LagrangeHost.Molecule.affected_by(nil, root, [role])

    assert "mise_pin" in names
    assert "cohost" in names
    refute "backups" in names
  end

  test "a role missing from every roles directory is no role", %{root: root} do
    scenario(root, "fx_epsilon", "- hosts: all\n  roles:\n    - some.collection.role\n")
    config = LagrangeHost.load(root)

    assert [] == LagrangeHost.Molecule.reaches(config, root, "fx_epsilon")
  end
end
