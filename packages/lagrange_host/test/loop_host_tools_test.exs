# protects: the tools the server prepush needed by hand are owned by the loop converge: the phx_new archive is installed for each account that lacks it and not again, socat stays in the base packages the loop play installs, and docker-buildx-plugin is installed beside the engine (SCR-003, task 4.5)
defmodule LagrangeHost.LoopHostToolsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles Path.join(LagrangeHost.priv(), "ansible/roles")

  @mix ~S"""
  #!/bin/sh
  echo "mix $* as $HOME" >> "$STUB_LOG"
  case "$1" in
    archive)
      ls "$HOME/.mix/archives" 2>/dev/null | sed 's/^/* /'
      ;;
    archive.install)
      [ -e "$STUB_INSTALL_FAILS" ] && exit 1
      mkdir -p "$HOME/.mix/archives" && touch "$HOME/.mix/archives/phx_new-1.8.14"
      ;;
  esac
  exit 0
  """

  defp converge(dir, accounts, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    # The stub reads which account it was called for from its own argument list.
    as = """
    #!/bin/sh
    acct=$2
    shift 2
    home="$STUB_HOMES/$acct"
    mkdir -p "$home"
    exec env "HOME=$home" "$@"
    """

    File.write!(Path.join(bin, "lagrange-as"), as)
    File.chmod!(Path.join(bin, "lagrange-as"), 0o755)
    File.write!(Path.join(bin, "mix"), @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    File.touch!(Path.join(dir, "log"))
    fails = Path.join(dir, "install_fails")
    if opts[:install_fails], do: File.touch!(fails), else: File.rm(fails)

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_toolchain_as" => Path.join(bin, "lagrange-as"),
            "lagrange_toolchain_phx_new_accounts" => accounts
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "toolchain",
                "tasks_from" => "phx_new.yml"
              }
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_INSTALL_FAILS", fails},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp installs(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.count(&(&1 =~ "archive.install hex phx_new"))
  end

  defp yaml!(path), do: YamlElixir.read_from_file!(Path.join(@roles, path))

  describe "SCR-003 phx_new" do
    test "each account that lacks the archive gets it, and a second converge changes nothing",
         %{tmp_dir: dir} do
      {out, 0} = converge(dir, ["dev1", "dev2"])

      for acct <- ["dev1", "dev2"] do
        assert File.exists?(Path.join([dir, "homes", acct, ".mix/archives/phx_new-1.8.14"])), out
      end

      assert installs(dir) == 2

      {out, 0} = converge(dir, ["dev1", "dev2"])
      assert out =~ "changed=0", out
      assert installs(dir) == 2
    end

    test "an install that leaves no archive fails the converge naming the account", %{
      tmp_dir: dir
    } do
      {out, status} = converge(dir, ["dev1"], install_fails: true)

      assert status != 0
      assert out =~ "dev1", out
    end
  end

  describe "SCR-003 packages" do
    test "socat is in the base packages and the loop play runs the base role" do
      assert "socat" in yaml!("base/defaults/main.yml")["lagrange_base_packages"]

      roles = Path.join(@roles, "roles.exs")
      assert File.exists?(roles)
      assert File.read!(roles) =~ ~r/loop:.*"base"/s
    end

    test "docker-buildx-plugin is installed beside the engine and read back per account" do
      apt =
        Enum.find(yaml!("loop_host/tasks/docker.yml"), fn task ->
          match?(%{"ansible.builtin.apt" => %{"name" => _}}, task)
        end)

      names = apt["ansible.builtin.apt"]["name"]
      assert Enum.any?(names, &String.starts_with?(&1, "docker-buildx-plugin"))
      assert Enum.any?(names, &String.starts_with?(&1, "docker-ce="))

      readback = yaml!("loop_host/tasks/docker_account.yml")
      assert Enum.any?(readback, &(inspect(&1) =~ "buildx"))
    end
  end

  describe "deployment/FR-252 group docker" do
    test "each loop account is removed from the group docker before its engine is set up" do
      tasks = yaml!("loop_host/tasks/docker.yml")
      index = fn needle -> Enum.find_index(tasks, &(inspect(&1) =~ needle)) end

      assert removal = index.("gpasswd -d")
      assert removal < index.("docker_account.yml")
      assert Enum.at(tasks, removal)["changed_when"] == true
    end
  end
end
