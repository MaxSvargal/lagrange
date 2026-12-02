defmodule Mix.Tasks.Host.LintTest do
  @moduledoc "`deployment/FR-281`: `mix host.lint` lints the roles the converge runs."
  use ExUnit.Case, async: false

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  @tag scenario: "deployment/FR-281/S1"
  test "a bare command in a product role fails the lint, naming its file and line", %{
    tmp_dir: dir
  } do
    role = Path.join(dir, "ops/ansible/roles/fixture/tasks")
    File.mkdir_p!(role)
    File.mkdir_p!(Path.join(dir, "ops/ansible/inventory"))
    File.write!(Path.join(dir, "ops/host.exs"), ~s|%{release: "demo"}|)
    File.write!(Path.join(dir, "ops/ansible/inventory/hosts.yml"), "all:\n  hosts:\n    box:\n")

    File.write!(Path.join(dir, "ops/ansible/site.yml"), """
    ---
    - name: Converge the fixture
      hosts: all
      roles:
        - role: fixture
    """)

    File.write!(Path.join(role, "main.yml"), """
    ---
    - name: Read the clock
      ansible.builtin.command: date
    """)

    File.cd!(dir, fn ->
      assert_raise Mix.Error, fn -> Mix.Tasks.Host.Lint.run([]) end
    end)

    assert_received {:mix_shell, :info, [out]}
    assert out =~ ~r"roles/fixture/tasks/main\.yml:2"
    assert out =~ "no-changed-when"
  end
end
