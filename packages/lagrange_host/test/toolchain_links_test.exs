# protects: a pinned executable that a hand install or a second pinned tool already holds is named, with the paths that claim it, and a duplicate does not print the hand-install text (deployment/FR-248)
defmodule LagrangeHost.ToolchainLinksTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @links Path.join(LagrangeHost.package_roles(), "toolchain/tasks/links.yml")
  @asserts [
    "No executable in the link directory is a hand install",
    "No executable is claimed by two installs"
  ]

  defp converge(dir, rows) do
    tasks =
      for %{"name" => name} = task <- YamlElixir.read_all_from_file!(@links) |> List.flatten(),
          name in @asserts,
          do: task

    File.write!(Path.join(dir, "tasks.json"), JSON.encode!(tasks))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_toolchain_link_dir: /usr/local/bin
        lagrange_toolchain_rows: #{JSON.encode!(rows)}
      tasks:
        - ansible.builtin.import_tasks: tasks.json
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
    )
  end

  test "distinct executables, none a regular file, pass", %{tmp_dir: dir} do
    assert {out, 0} = converge(dir, [["node", "/n/node", "-"], ["uv", "/u/uv", "link:/u/uv"]])
    assert out =~ "failed=0"
  end

  test "a duplicate names the executable and both paths, not a hand install", %{tmp_dir: dir} do
    rows = [
      ["openspec", "/node/bin/openspec", "-"],
      ["node", "/node/bin/node", "-"],
      ["openspec", "/npm/bin/openspec", "-"]
    ]

    assert {out, status} = converge(dir, rows)
    assert status != 0
    assert out =~ "openspec (/node/bin/openspec, /npm/bin/openspec)"
    refute out =~ "someone's hand install"
  end

  test "a regular file is named as a hand install, not as a duplicate", %{tmp_dir: dir} do
    assert {out, status} = converge(dir, [["openspec", "/npm/bin/openspec", "file"]])
    assert status != 0
    assert out =~ "regular file named openspec"
    refute out =~ "more than one"
  end
end
