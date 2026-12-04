# protects: deployment/FR-485/S1, the toolchain converge sets LANG=C.UTF-8 in the system locale file, once
defmodule LagrangeHost.ToolchainLocaleTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-485/S1"

  import LagrangeHost.LoopHostCase, only: [user: 0, group: 0]

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @main Path.join(LagrangeHost.package_roles(), "toolchain/tasks/main.yml")

  defp converge(dir, file) do
    tasks =
      for %{"name" => "The host's locale is UTF-8" <> _} = task <-
            YamlElixir.read_all_from_file!(@main) |> List.flatten() do
        if task["ansible.builtin.lineinfile"] do
          update_in(
            task["ansible.builtin.lineinfile"],
            &Map.merge(&1, %{"owner" => user(), "group" => group()})
          )
        else
          task
        end
      end

    File.write!(Path.join(dir, "tasks.json"), JSON.encode!(tasks))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_toolchain_locale_file: #{JSON.encode!(file)}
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

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  for {name, before} <- [{"no LANG", "LANGUAGE=en\n"}, {"LANG=C", "LANG=C\nLANGUAGE=en\n"}] do
    test "a locale file with #{name} gets LANG=C.UTF-8 once", %{tmp_dir: dir} do
      file = Path.join(dir, "locale")
      File.write!(file, unquote(before))

      assert {out, 0} = converge(dir, file)
      assert changed(out) == 1, out

      assert file
             |> File.read!()
             |> String.split("\n", trim: true)
             |> Enum.filter(&(&1 =~ ~r/^LANG=/)) == ["LANG=C.UTF-8"]

      assert File.read!(file) =~ "LANGUAGE=en"

      assert {again, 0} = converge(dir, file)
      assert changed(again) == 0, again
    end
  end

  test "a symlinked locale file is written through and stays unchanged on the next converge",
       %{tmp_dir: dir} do
    target = Path.join(dir, "locale.conf")
    File.write!(target, "LANG=C\n")
    link = Path.join(dir, "locale")
    File.ln_s!("locale.conf", link)
    {:ok, %{mode: link_mode}} = File.lstat(link)

    assert {out, 0} = converge(dir, link)
    assert changed(out) == 1, out
    assert File.read!(target) == "LANG=C.UTF-8\n"
    assert {:ok, "locale.conf"} = File.read_link(link)
    assert {:ok, %{mode: ^link_mode}} = File.lstat(link)

    assert {again, 0} = converge(dir, link)
    assert changed(again) == 0, again
  end

  test "a locale path that links to the locale file, as on Ubuntu 24.04, gets LANG=C.UTF-8 once and stays a link",
       %{tmp_dir: dir} do
    target = Path.join(dir, "locale.conf")
    link = Path.join(dir, "locale")
    File.write!(target, "LANG=C\n")
    File.chmod!(target, 0o644)
    File.ln_s!("locale.conf", link)

    assert {out, 0} = converge(dir, link)
    assert changed(out) == 1, out

    assert {:ok, "locale.conf"} = File.read_link(link)
    assert File.read!(target) == "LANG=C.UTF-8\n"
    assert Bitwise.band(File.stat!(target).mode, 0o7777) == 0o644

    assert {again, 0} = converge(dir, link)
    assert changed(again) == 0, again
  end
end
