defmodule LagrangeHost.OldNamesTest do
  @moduledoc "`deployment/FR-099`: the old `axonn` inventory and script names are read until 2026-12-31."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @old_names Path.join(LagrangeHost.package_roles(), "base/tasks/old_names.yml")

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  defp play(dir, inventory_vars) do
    File.write!(Path.join(dir, "inventory.yml"), """
    all:
      hosts:
        localhost:
          ansible_connection: local
          #{Enum.map_join(inventory_vars, "\n      ", fn {k, v} -> "#{k}: #{v}" end)}
    """)

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      pre_tasks:
        - ansible.builtin.include_tasks: #{@old_names}
      tasks:
        - ansible.builtin.debug:
            msg: "product={{ lagrange_release_name }}"
    """)

    System.cmd(
      "uvx",
      [
        "--from",
        "ansible-core==#{ansible_core()}",
        "ansible-playbook",
        "-i",
        "inventory.yml",
        "play.yml"
      ],
      cd: dir,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}]
    )
  end

  describe "deployment/FR-099/S1" do
    @describetag scenario: "deployment/FR-099/S1"

    @tag subject: "deployment/FR-099/S1"
    test "an inventory under the old names still converges, with one line naming the new ones",
         %{tmp_dir: dir} do
      {out, 0} = play(dir, axonn_release_name: "reelsberry")

      assert out =~ "product=reelsberry"
      assert [_] = Regex.scan(~r/axonn_release_name are read until 2026-12-31/, out)
      assert out =~ "set lagrange_release_name instead, or run mix lagrange.upgrade"
    end

    test "a new name in the inventory wins and nothing is named", %{tmp_dir: dir} do
      {out, 0} = play(dir, axonn_release_name: "old", lagrange_release_name: "new")

      assert out =~ "product=new"
      refute out =~ "are read until"
    end

    test "the generated playbook maps the old names before anything else", %{tmp_dir: root} do
      File.write!(
        Path.join(root, "ops/host.exs") |> tap(&File.mkdir_p!(Path.dirname(&1))),
        inspect(%{release: "demo"})
      )

      config = LagrangeHost.load(root)
      site = LagrangeHost.Playbook.derive(config, root, [])["site.yml"]

      [_, pre] = String.split(site, "pre_tasks:\n", parts: 2)

      assert pre =~
               ~r/\A\s+- name: The inventory's old variable names\n.*\n\s+name: base\n\s+tasks_from: old_names/
    end

    test "the generated playbook maps the old names on a run limited with --tags", %{
      tmp_dir: root
    } do
      File.mkdir_p!(Path.join(root, "ops"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
      site = LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [])["site.yml"]
      [_, pre] = String.split(site, "  pre_tasks:\n", parts: 2)
      [old_names | _] = String.split(pre, ~r/(?=^    - name: )/m, trim: true)

      File.write!(Path.join(root, "inventory.yml"), """
      all:
        hosts:
          localhost:
            ansible_connection: local
            axonn_release_name: reelsberry
      """)

      File.write!(Path.join(root, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        pre_tasks:
      #{old_names}  tasks:
          - ansible.builtin.debug:
              msg: "product={{ lagrange_release_name }}"
            tags: [x]
      """)

      {out, status} =
        System.cmd(
          "uvx",
          ~w(--from ansible-core==#{ansible_core()} ansible-playbook -i inventory.yml play.yml --tags x),
          cd: root,
          stderr_to_stdout: true,
          env: [{"ANSIBLE_NOCOLOR", "1"}, {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}]
        )

      assert status == 0, out
      assert out =~ "product=reelsberry"
    end
  end

  describe "deployment/FR-099/S3" do
    @describetag scenario: "deployment/FR-099/S3"

    @tag subject: "deployment/FR-099/S3"
    test "a host script reads AXONN_ROOT for the window and names LAGRANGE_ROOT once" do
      script = Path.join(LagrangeHost.priv(), "bin/old-names.sh")

      {out, 0} =
        System.cmd(
          "bash",
          ["-c", ". \"$0\" && . \"$0\" && printf 'root=%s\\n' \"$LAGRANGE_ROOT\"", script],
          env: [{"AXONN_ROOT", "/srv/old"}, {"LAGRANGE_ROOT", nil}],
          stderr_to_stdout: true
        )

      assert out =~ "root=/srv/old\n"
      assert [_] = Regex.scan(~r/AXONN_ROOT is read until 2026-12-31; set LAGRANGE_ROOT/, out)
    end
  end
end
