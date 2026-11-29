# protects: deployment/FR-473/S1, the toolchain converge sets git's init.defaultBranch to main system-wide, so any
# account's new repository starts on main
defmodule LagrangeHost.ToolchainGitDefaultBranchTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-473/S1"

  import LagrangeHost.LoopHostCase, only: [user: 0, group: 0]

  @ansible Path.join(LagrangeHost.priv(), "ansible")
  @pins Path.join(@ansible, "tools.pin")
  @main Path.join(LagrangeHost.package_roles(), "toolchain/tasks/main.yml")

  setup_all do
    install = fn args ->
      {out, status} = LagrangeHost.LocalPlay.cmd(args, cd: @ansible, stderr_to_stdout: true)
      if status != 0, do: IO.puts(out)
      status
    end

    LagrangeHost.Tools.ensure_dir(%{pin: @pins}, @ansible, @ansible, install: install)
    :ok
  end

  defp converge(dir, gitconfig) do
    tasks =
      for %{"name" => "Git starts a new repository on main" <> _} = task <-
            YamlElixir.read_all_from_file!(@main) |> List.flatten() do
        update_in(
          task["community.general.ini_file"],
          &Map.merge(&1, %{"path" => gitconfig, "owner" => user(), "group" => group()})
        )
      end

    File.write!(Path.join(dir, "tasks.json"), JSON.encode!(tasks))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      tasks:
        - ansible.builtin.import_tasks: tasks.json
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"ANSIBLE_COLLECTIONS_PATH", Path.join(@ansible, ".collections")},
        {"PYTHONDONTWRITEBYTECODE", "1"}
      ]
    )
  end

  test "an account's git init after the converge starts on main", %{tmp_dir: dir} do
    gitconfig = Path.join(dir, "gitconfig")

    assert {out, 0} = converge(dir, gitconfig)
    assert out =~ "failed=0", out

    repo = Path.join(dir, "repo")

    {_, 0} =
      System.cmd("git", ["init", "-q", repo],
        env: [
          {"GIT_CONFIG_SYSTEM", gitconfig},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_NOSYSTEM", nil}
        ]
      )

    assert {"refs/heads/main\n", 0} = System.cmd("git", ["-C", repo, "symbolic-ref", "HEAD"])
  end
end
