defmodule LagrangeHost.ReleaseEnvPreviousTest do
  @moduledoc "`deployment/FR-146`: a rewrite of the release environment keeps the replaced file until the overlap ends."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @role Path.join(LagrangeHost.package_roles(), "platform")
  @tasks Path.join(@role, "tasks/release_env.yml")
  @renames [%{old: "OLD_NAME", new: "NEW_NAME"}]

  defp the_tasks(dir) do
    tasks = YamlElixir.read_from_file!(@tasks)
    block = Enum.find(tasks, &is_list(&1["block"]))
    index = Enum.find_index(tasks, &(&1 == block))

    write =
      block["block"]
      |> Enum.find(&Map.has_key?(&1, "ansible.builtin.template"))
      |> Map.update!("ansible.builtin.template", fn args ->
        args |> Map.drop(~w(owner group)) |> Map.put("src", "#{@role}/templates/release.env.j2")
      end)

    [write | Enum.slice(tasks, index + 1, 2)]
    |> JSON.encode!()
    |> String.replace("/etc/{{ lagrange_product }}/{{ lagrange_product }}.env", env_file(dir))
  end

  defp env_file(dir), do: Path.join(dir, "demo.env")
  defp previous(dir), do: env_file(dir) <> ".previous"

  defp converge(dir, rendered, renames, release) do
    File.write!(Path.join(dir, "env.j2"), rendered)
    File.write!(Path.join(dir, "tasks.yml"), the_tasks(dir))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars:
        lagrange_product: demo
        lagrange_release_env_template: #{dir}/env.j2
        lagrange_env_renames: #{JSON.encode!(renames)}
        lagrange_env_release: #{release}
      tasks:
        - ansible.builtin.slurp:
            src: #{env_file(dir)}
          register: lagrange_env_current
          no_log: true
          failed_when: false
        - ansible.builtin.import_tasks: tasks.yml
    """)

    playbook(dir, "-v")
  end

  defp playbook(dir, flag) do
    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook #{flag} -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_FILTER_PLUGINS", Path.join(@role, "filter_plugins")}
      ]
    )
  end

  describe "deployment/FR-146" do
    @tag subject: "deployment/FR-146/S1"
    test "S1: a rewrite keeps the replaced bytes at its mode, and prints no value", %{
      tmp_dir: dir
    } do
      assert {out, 0} = converge(dir, "TOKEN=first-value\n", [], "a")
      refute File.exists?(previous(dir))
      refute out =~ "first-value"

      assert {out, 0} = converge(dir, "TOKEN=second-value\n", [], "a")

      assert File.read!(previous(dir)) == "TOKEN=first-value\n"
      assert File.read!(env_file(dir)) == "TOKEN=second-value\n"
      assert %{mode: mode} = File.stat!(previous(dir))
      assert Bitwise.band(mode, 0o777) == 0o600
      assert File.ls!(dir) |> Enum.count(&String.contains?(&1, ".env.")) == 1
      refute out =~ "first-value"
      refute out =~ "second-value"
    end

    @tag subject: "deployment/FR-146/S2"

    test "S2: an unchanged file with no overlap loses the copy", %{tmp_dir: dir} do
      assert {_, 0} = converge(dir, "TOKEN=first-value\n", [], "a")
      assert {_, 0} = converge(dir, "TOKEN=second-value\n", [], "a")
      assert File.exists?(previous(dir))

      assert {_, 0} = converge(dir, "TOKEN=second-value\n", [], "a")
      refute File.exists?(previous(dir))
    end

    @tag subject: "deployment/FR-146/S2"

    test "S2: the copy stays through the overlap and its contraction, then goes", %{tmp_dir: dir} do
      File.write!(env_file(dir), "OLD_NAME=held-value\n")
      File.chmod!(env_file(dir), 0o600)

      assert {_, 0} = converge(dir, "OTHER=1\n", @renames, "a")
      assert File.read!(env_file(dir)) =~ "# lagrange_env_overlap a"
      assert File.read!(previous(dir)) == "OLD_NAME=held-value\n"

      assert {_, 0} = converge(dir, "OTHER=1\n", @renames, "a")
      assert File.read!(previous(dir)) == "OLD_NAME=held-value\n"

      assert {_, 0} = converge(dir, "OTHER=1\n", @renames, "b")
      refute File.read!(env_file(dir)) =~ "OLD_NAME"
      assert File.read!(previous(dir)) =~ "# lagrange_env_overlap a"

      assert {_, 0} = converge(dir, "OTHER=1\n", @renames, "b")
      refute File.exists?(previous(dir))
    end

    @tag subject: "deployment/FR-146/S2"

    test "S2: check mode removes nothing and reports no drift", %{tmp_dir: dir} do
      assert {_, 0} = converge(dir, "TOKEN=first-value\n", [], "a")
      assert {_, 0} = converge(dir, "TOKEN=second-value\n", [], "a")

      {out, 0} = playbook(dir, "--check")
      assert out =~ "changed=0"
      assert File.exists?(previous(dir))
    end
  end
end
