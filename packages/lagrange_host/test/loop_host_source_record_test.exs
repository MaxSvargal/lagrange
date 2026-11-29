# protects: the loop host records the Lagrange revision and tags of every converge, a tag-scoped one included (deployment/FR-474)
defmodule LagrangeHost.LoopHostSourceRecordTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  @tag scenario: "deployment/FR-474/S3"
  test "the record survives a tag-scoped converge", %{tmp_dir: dir} do
    record = Path.join(dir, "lagrange-source")

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_loop_source_file: #{record}
        lagrange_source: {commit: c0ffee, ref: fix}
      tasks:
        - ansible.builtin.import_role:
            name: loop_host
            tasks_from: source
          tags: [loop_host]
    """)

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{ansible_core()}", "ansible-playbook", "-i", "localhost,"] ++
          ["--tags", "access", "play.yml"],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}
        ]
      )

    assert status == 0, out
    assert File.read!(record) == "commit c0ffee\nref fix\ntags access\n"
  end
end
