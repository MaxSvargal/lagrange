defmodule LagrangeHost.CheckModeFlushTest do
  @moduledoc """
  A `meta` task's `when:` runs outside the play's `ignore_errors`, so it must hold when the task
  it reads failed under `--check` on a host the converge has not touched (`deployment/FR-096/S4`).
  """
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @tasks Path.join(LagrangeHost.package_roles(), "confinement/tasks/swap_and_oom.yml")

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  defp flush_condition do
    [_, condition] =
      Regex.run(~r/ansible\.builtin\.meta: flush_handlers\n\s+when: (.+)\n/, File.read!(@tasks))

    condition
  end

  defp run(dir, uid) do
    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      ignore_errors: "{{ ansible_check_mode }}"
      tasks:
        - ansible.builtin.stat:
            path: "/nonexistent/#{uid}"
          register: lagrange_user_runtime
        - ansible.builtin.meta: flush_handlers
          when: #{flush_condition()}
        - ansible.builtin.debug:
            msg: past the flush
    """)

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{ansible_core()}", "ansible-playbook", "-i", "localhost,"] ++
        ["--check", "play.yml"],
      cd: dir,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}]
    )
  end

  @tag scenario: "deployment/FR-096/S4"
  @tag subject: "deployment/FR-096/S4/no-serving-account-yet"
  test "--check passes the flush on a host with no serving account yet", %{tmp_dir: dir} do
    assert {out, 0} = run(dir, "{{ lagrange_uid }}")
    assert out =~ "past the flush"
  end
end
