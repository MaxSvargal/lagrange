defmodule LagrangeHost.HostScenariosRenderTest do
  @moduledoc "`testing/FR-1004`: `mix host.scenarios render` fails on a role's undefined name with no container."

  # protects: a name a task uses outside the loop that binds it fails precommit, not a converge on a VM
  # Sync: node_global -- it swaps the node's Mix.shell to read what the task prints.
  use ExUnit.Case, async: false

  alias Mix.Tasks.Host.Scenarios

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  setup %{tmp_dir: root} do
    put(root, "ops/host.exs", inspect(%{release: "shop"}))

    put(
      root,
      "ops/ansible/tools.pin",
      File.read!(Path.join(LagrangeHost.priv(), "ansible/tools.pin"))
    )

    shell = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(shell) end)
    %{root: root}
  end

  defp put(root, path, text) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  # Scenario `name` converging the one role `role`, whose files `files` gives by path in the role.
  defp scenario(root, name, role, files, molecule \\ "") do
    for {path, text} <- files, do: put(root, "ops/ansible/roles/#{role}/#{path}", text)

    put(root, "ops/ansible/molecule/#{name}/molecule.yml", """
    driver:
      name: default
    provisioner:
      name: ansible
    #{molecule}
    """)

    put(root, "ops/ansible/molecule/#{name}/converge.yml", """
    - name: Converge
      hosts: all
      roles:
        - #{role}
    """)
  end

  defp render(root, name) do
    result =
      try do
        Scenarios.run(["render", name], root: root)
      rescue
        error in Mix.Error -> {:raised, error.message}
      end

    {result, shell_lines()}
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  @tag subject: "testing/FR-1004/S1"
  test "testing/FR-1004/S1 a loop variable used outside its loop fails, naming scenario, file, line and name",
       %{root: root} do
    scenario(root, "rx_loop", "rx_parts", %{
      "vars/main.yml" => ~s(rx_parts_unit: "lagrange-{{ rx_part }}.service"\n),
      "tasks/main.yml" => """
      - name: Each part
        ansible.builtin.include_tasks: part.yml
        loop: [a, b]
        loop_control:
          loop_var: rx_part

      - name: The status of the last part
        ansible.builtin.command: systemctl is-active {{ rx_parts_unit }}
        changed_when: false
      """,
      "tasks/part.yml" => """
      - name: One part
        ansible.builtin.debug:
          msg: "{{ rx_parts_unit }}"
      """
    })

    assert {{:raised, message}, lines} = render(root, "rx_loop")
    assert message =~ "1 undefined name(s) in rx_loop"

    assert "  rx_loop: ops/ansible/roles/rx_parts/tasks/main.yml:7: rx_part is undefined" in lines
    refute Enum.any?(lines, &(&1 =~ "part.yml"))
  end

  @tag subject: "testing/FR-1004/S2"
  test "testing/FR-1004/S2 a task under a condition false for the scenario is skipped",
       %{root: root} do
    scenario(root, "rx_guard", "rx_guarded", %{
      "defaults/main.yml" => "rx_guarded_on: false\n",
      "tasks/main.yml" => """
      - name: Only when on
        ansible.builtin.debug:
          msg: "{{ rx_guarded_never }}"
        when: rx_guarded_on | bool
      """
    })

    assert {:ok, lines} = render(root, "rx_guard")
    assert "host.scenarios render: 1 scenario(s), no undefined name" in lines
  end

  @tag subject: "testing/FR-1004/S3"
  test "testing/FR-1004/S3 a name an earlier task registers renders", %{root: root} do
    scenario(root, "rx_register", "rx_probe", %{
      "tasks/main.yml" => """
      - name: Probe
        ansible.builtin.command: uname -r
        register: rx_probe_kernel
        changed_when: rx_probe_kernel.rc != 0

      - name: Use it
        ansible.builtin.debug:
          msg: "{{ rx_probe_kernel.stdout | trim }}"
        when: rx_probe_kernel.stdout != ''
      """
    })

    assert {:ok, lines} = render(root, "rx_register")
    refute Enum.any?(lines, &(&1 =~ "is undefined"))
  end

  @tag subject: "testing/FR-1004/S3"
  test "a task skipped by its condition still registers its name, as Ansible does", %{root: root} do
    scenario(root, "rx_skipped", "rx_skipped", %{
      "defaults/main.yml" => "rx_skipped_forward: []\n",
      "tasks/main.yml" => """
      - name: The owner's home, only with a forward row
        ansible.builtin.stat:
          path: /home/owner
        register: rx_skipped_home
        when: rx_skipped_forward | length > 0

      - name: Use it
        ansible.builtin.debug:
          msg: "{{ rx_skipped_home.skipped }}"
      """
    })

    assert {:ok, lines} = render(root, "rx_skipped")
    refute Enum.any?(lines, &(&1 =~ "is undefined"))
  end

  @tag subject: "testing/FR-1004/S3"
  test "a var passed as one expression over a registered name keeps its attributes",
       %{root: root} do
    scenario(root, "rx_passed", "rx_passed", %{
      "tasks/main.yml" => """
      - name: The runtime directory
        ansible.builtin.stat:
          path: /run/user/1000
        register: rx_passed_runtime

      - name: Check it
        ansible.builtin.include_tasks: check.yml
        vars:
          rx_passed_seen: "{{ rx_passed_runtime }}"
      """,
      "tasks/check.yml" => """
      - name: Only with the directory
        ansible.builtin.debug:
          msg: "{{ rx_passed_seen.stat.path }}"
        when: rx_passed_seen.stat.exists
      """
    })

    assert {:ok, lines} = render(root, "rx_passed")
    refute Enum.any?(lines, &(&1 =~ "is undefined"))
  end

  @tag subject: "testing/FR-1004/S4"
  test "testing/FR-1004/S4 a listed name passes and is printed with its reason", %{root: root} do
    scenario(
      root,
      "rx_listed",
      "rx_listed",
      %{
        "tasks/main.yml" => """
        - name: Use the host's name
          ansible.builtin.template:
            src: unit.j2
            dest: /tmp/rx.unit
        """,
        "templates/unit.j2" => "[Unit]\nDescription={{ rx_listed_host }}\n"
      },
      """
        lagrange_render_unbound:
          rx_listed_host: the host's bootstrap writes it before the converge
      """
    )

    assert {:ok, lines} = render(root, "rx_listed")

    assert "  rx_listed: rx_listed_host is listed unbound: the host's bootstrap writes it before the converge" in lines

    refute Enum.any?(lines, &(&1 =~ "is undefined"))
  end

  test "an undefined name in a template names the template's line", %{root: root} do
    scenario(root, "rx_template", "rx_unit", %{
      "tasks/main.yml" => """
      - name: The unit
        ansible.builtin.template:
          src: unit.j2
          dest: /tmp/rx.unit
      """,
      "templates/unit.j2" => "[Unit]\nDescription={{ rx_unit_missing }}\n"
    })

    assert {{:raised, _message}, lines} = render(root, "rx_template")

    assert "  rx_template: ops/ansible/roles/rx_unit/templates/unit.j2:2: rx_unit_missing is undefined" in lines
  end
end
