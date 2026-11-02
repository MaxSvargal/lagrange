defmodule LagrangeHost.OldNamesTest do
  @moduledoc "`deployment/FR-099` and `deployment/FR-123`: the old inventory keys, and a variable's rename over one deploy."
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

  describe "deployment/FR-123/S2" do
    @describetag scenario: "deployment/FR-123/S2"

    defp render(dir, written) do
      env_file = Path.join(dir, "product.env")
      File.write!(Path.join(dir, "env.j2"), written)

      File.write!(Path.join(dir, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_env_current_release: #{dir}/current
          lagrange_release_env_template: #{dir}/env.j2
          lagrange_env_renames: [{old: OLD_NAME, new: LAGRANGE_NAME}]
        tasks:
          - ansible.builtin.slurp:
              src: #{env_file}
            register: lagrange_env_current
            failed_when: false
          - ansible.builtin.include_role:
              name: platform
              tasks_from: env_release.yml
          - ansible.builtin.template:
              src: #{LagrangeHost.package_roles()}/platform/templates/release.env.j2
              dest: #{env_file}
      """)

      assert {out, 0} =
               System.cmd(
                 "uvx",
                 [
                   "--from",
                   "ansible-core==#{ansible_core()}",
                   "ansible-playbook",
                   "-i",
                   "localhost,",
                   "-c",
                   "local",
                   "play.yml"
                 ],
                 cd: dir,
                 stderr_to_stdout: true,
                 env: [
                   {"ANSIBLE_NOCOLOR", "1"},
                   {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}
                 ]
               )

      assert out =~ "failed=0", out
      File.read!(env_file)
    end

    defp serve(dir, release) do
      link = Path.join(dir, "current")
      File.rm(link)
      File.mkdir_p!(Path.join(dir, release))
      File.ln_s!(Path.join(dir, release), link)
    end

    @tag subject: "deployment/FR-123/S2"
    test "the host holds both names until the serving release changes", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "product.env"), "OLD_NAME=value\nOTHER=1\n")
      serve(dir, "a")

      during = render(dir, "OTHER=1\n")
      assert during =~ ~r/^LAGRANGE_NAME=value$/m
      assert during =~ ~r/^OLD_NAME=value$/m

      assert render(dir, "OTHER=1\n") == during

      serve(dir, "b")
      after_deploy = render(dir, "OTHER=1\n")
      assert after_deploy == "OTHER=1\nLAGRANGE_NAME=value\n"

      assert render(dir, "OTHER=1\n") == after_deploy
    end

    @tag subject: "deployment/FR-123/S2/a-template-still-writing-the-old-name-mo"
    test "a template still writing the old name moves it to the new one", %{tmp_dir: dir} do
      serve(dir, "a")

      assert render(dir, "OLD_NAME=value\nOTHER=1\n") == "OTHER=1\nLAGRANGE_NAME=value\n"
    end

    @tag subject: "deployment/FR-123/S2/a-host-with-neither-name-gains-neither"
    test "a host with neither name gains neither", %{tmp_dir: dir} do
      serve(dir, "a")

      assert render(dir, "OTHER=1\n") == "OTHER=1\n"
    end
  end
end
