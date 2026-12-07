defmodule LagrangeHost.LoopHostOperatorTest do
  @moduledoc """
  `deployment/FR-1521`: a loop operator account acts for the orchestrator's delegated
  agents through `lagrange-loopops` and `lagrange-as` only.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @wrapper Path.join(@role, "files/lagrange-loopops")

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp operator_host(dir) do
    bin = Path.join(dir, "bin")
    home = Path.join(dir, "home/dev1")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(home, "loops/lagrange"))

    stub(bin, "getent", ~s(echo "dev1:x:1000:1000::#{home}:/bin/bash"\n))

    stub(bin, "lagrange-as", ~S"""
    printf '%s\n' "$@" > "$STUB_LOG"
    """)

    stub(bin, "lagrange-worktree-owners", ~S"""
    printf 'owners %s\n' "$*" >> "$STUB_LOG"
    """)

    conf = Path.join(dir, "loopops.conf")

    File.write!(conf, """
    OWNER=dev1
    LAGRANGE_AS="#{bin}/lagrange-as"
    WORKTREE_OWNERS="#{bin}/lagrange-worktree-owners"
    REPOS="lagrange=~/loops/lagrange"
    ROOTS="~/loops/_loop"
    """)

    %{bin: bin, home: home, conf: conf, log: Path.join(dir, "log")}
  end

  defp loopops(host, args, env \\ []) do
    System.cmd(@wrapper, args,
      stderr_to_stdout: true,
      env:
        [
          {"LAGRANGE_LOOPOPS_CONF", host.conf},
          {"STUB_LOG", host.log},
          {"SUDO_USER", nil},
          {"PATH", host.bin <> ":" <> System.get_env("PATH")}
        ] ++ env
    )
  end

  defp called(host) do
    case File.read(host.log) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      _ -> []
    end
  end

  describe "the loop command wrapper (deployment/FR-1521)" do
    @tag scenario: "deployment/FR-1521/S2"
    test "an allowed verb runs as the owner in its checkout with actor orchestrator", %{
      tmp_dir: dir
    } do
      host = operator_host(dir)
      assert {_, 0} = loopops(host, ~w(lagrange priority add-thing 4))

      [owner, "sh", "-c", script, "sh", cwd, env_file | rest] = called(host)
      assert owner == "dev1"
      assert cwd == Path.join(host.home, "loops/lagrange")
      assert env_file == Path.join(host.home, ".config/lagrange/lagrange.env")
      assert script =~ "GATEHOUSE_ACTOR=orchestrator"
      assert script =~ "mix lagrange.loop"
      assert rest == ~w(priority add-thing 4 --by orchestrator)
    end

    @tag scenario: "deployment/FR-1521/S2"
    test "status and inbox take no actor switch", %{tmp_dir: dir} do
      host = operator_host(dir)
      assert {_, 0} = loopops(host, ~w(lagrange status --json))
      assert Enum.take(called(host), -2) == ~w(status --json)
    end

    @tag scenario: "deployment/FR-1521/S2"
    test "a person-only command is refused, naming it and the actor, and nothing runs", %{
      tmp_dir: dir
    } do
      host = operator_host(dir)

      for verb <- ~w(approve stop land start resume setup) do
        assert {out, 1} = loopops(host, ["lagrange", verb, "x"])
        assert out =~ "refused #{verb}"
        assert out =~ "actor orchestrator"
      end

      assert called(host) == []
    end

    @tag scenario: "deployment/FR-1521/S2"
    test "a caller's own --by is refused", %{tmp_dir: dir} do
      host = operator_host(dir)
      assert {out, 1} = loopops(host, ~w(lagrange answer 12 yes --by person))
      assert out =~ "refused --by"
      assert {_, 1} = loopops(host, ~w(lagrange decide 12 --by=person))
      assert called(host) == []
    end

    test "an unknown repository is named and nothing runs", %{tmp_dir: dir} do
      host = operator_host(dir)
      assert {out, 2} = loopops(host, ~w(other status))
      assert out =~ "no repository other"
      assert called(host) == []
    end

    test "under sudo the settings path is the fixed one", %{tmp_dir: dir} do
      host = operator_host(dir)
      source = File.read!(@wrapper)
      assert source =~ ~s(conf="${LAGRANGE_LOOPOPS_CONF:-/etc/lagrange/loopops.conf}")

      # A converged host holds the real /etc/lagrange/loopops.conf: the copy reads an absent fixed path instead.
      fixed = Path.join(dir, "etc/lagrange/loopops.conf")
      copy = Path.join(dir, "lagrange-loopops")
      File.write!(copy, String.replace(source, "/etc/lagrange/loopops.conf", fixed))
      File.chmod!(copy, 0o755)

      assert {out, 2} =
               System.cmd(copy, ~w(lagrange status),
                 stderr_to_stdout: true,
                 env: [
                   {"LAGRANGE_LOOPOPS_CONF", host.conf},
                   {"STUB_LOG", host.log},
                   {"SUDO_USER", "loopops"},
                   {"PATH", host.bin <> ":" <> System.get_env("PATH")}
                 ]
               )

      assert out =~ "no settings at #{fixed}"
      assert called(host) == []
    end

    @tag scenario: "deployment/FR-1521/S2"
    test "repair runs the owners helper over each loop root of the owner", %{tmp_dir: dir} do
      host = operator_host(dir)
      assert {_, 0} = loopops(host, ~w(repair))
      assert called(host) == ["owners #{Path.join(host.home, "loops/_loop")}"]
    end
  end

  describe "the role's operator files (deployment/FR-1521)" do
    defp tasks(file), do: YamlElixir.read_from_file!(Path.join([@role, "tasks", file]))
    defp task(file, module), do: Enum.find(tasks(file), &is_map(&1[module]))

    @tag scenario: "deployment/FR-1521/S1"
    test "the sudoers lines are lagrange-as per listed account and the wrapper, never ALL" do
      lines =
        @role
        |> Path.join("templates/loop-operator.sudoers.j2")
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Enum.reject(&String.starts_with?(&1, ["#", "{%"]))

      op = "{{ lagrange_loop_operator }} ALL=(root) NOPASSWD: "

      assert lines == [
               op <> "{{ lagrange_loop_as }} {{ account }} *",
               op <> "{{ lagrange_loop_as }} -n {{ account }} *",
               op <> "{{ lagrange_loop_operator_wrapper }} *"
             ]

      template = File.read!(Path.join(@role, "templates/loop-operator.sudoers.j2"))
      assert template =~ "{% for account in lagrange_loop_operator_as %}"
    end

    @tag scenario: "deployment/FR-1521/S1"
    test "the accounts it acts as come from the owner, the Claude account rows and the pool" do
      defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
      targets = defaults["lagrange_loop_operator_targets"]

      for part <- [
            "lagrange_loop_owner.name",
            "lagrange_loop_claude_accounts",
            "lagrange_loop_pool_users"
          ],
          do: assert(targets =~ part)

      assert defaults["lagrange_loop_operator"] == ""
      assert defaults["lagrange_loop_operator_keys"] == []

      check = task("operator.yml", "ansible.builtin.command")
      assert check["loop"] == "{{ lagrange_loop_operator_targets }}"
    end

    @tag scenario: "deployment/FR-1521/S3"
    test "the account joins the loop group with no key made, and authorized_keys comes from the var" do
      user = task("operator.yml", "ansible.builtin.user")["ansible.builtin.user"]
      assert user["groups"] == "{{ lagrange_loop_group }}"
      assert user["generate_ssh_key"] == false

      keys =
        Enum.find(
          tasks("operator.yml"),
          &(get_in(&1, ["ansible.builtin.include_tasks", "file"]) == "operator_keys.yml")
        )

      assert keys["when"] =~ "lagrange_loop_operator_keys | length > 0"

      block =
        task("operator_keys.yml", "ansible.builtin.blockinfile")["ansible.builtin.blockinfile"]

      assert block["block"] =~ "lagrange_loop_operator_keys"
      assert block["mode"] == "0600"

      sudoers = task("operator.yml", "ansible.builtin.template")
      assert sudoers["ansible.builtin.template"]["validate"] =~ "visudo -cf"
    end

    @tag scenario: "deployment/FR-1521/S1"
    test "the role makes the operator only when named and removes its sudoers otherwise" do
      main = tasks("main.yml")

      inc =
        Enum.find(
          main,
          &(get_in(&1, ["ansible.builtin.include_tasks", "file"]) == "operator.yml")
        )

      assert inc["when"] =~ "lagrange_loop_operator | length > 0"

      off =
        Enum.find(main, fn t ->
          get_in(t, ["ansible.builtin.file", "path"]) == "{{ lagrange_loop_operator_sudoers }}"
        end)

      assert off["ansible.builtin.file"]["state"] == "absent"
      assert off["when"] =~ "lagrange_loop_operator | length == 0"
    end

    test "no role file holds a private key" do
      for file <- Path.wildcard(Path.join(@role, "**/*"), match_dot: true), File.regular?(file) do
        refute File.read!(file) =~ "PRIVATE KEY-----", file
      end
    end
  end
end
