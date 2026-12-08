defmodule LagrangeHost.CiPruneTest do
  @moduledoc """
  A converge prunes releases and the build checkout (`deployment/FR-2232`). Runs the `ci` role's
  prune tasks under LocalPlay with stub `release.sh` and `git`.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  describe "deployment/FR-2232/S1" do
    @describetag scenario: "deployment/FR-2232/S1"

    test "release.sh prune runs over the product root and git gc in the checkout", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "build/.git"))

      {out, status} = prune(dir)

      assert status == 0, out
      log = File.read!(Path.join(dir, "calls.log"))
      assert log =~ "release.sh prune root=/opt/demo release=demo", log
      assert log =~ "git -C #{dir}/build -c safe.directory=* gc --prune=now", log
    end

    test "a checkout that is not a git repository is not collected", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "build"))

      {out, status} = prune(dir)

      assert status == 0, out
      log = File.read!(Path.join(dir, "calls.log"))
      assert log =~ "release.sh prune", log
      refute log =~ "git ", log
    end
  end

  defp prune(dir) do
    bin = Path.join(dir, "bin")
    lib = Path.join(dir, "lib/bin")
    File.mkdir_p!(bin)
    File.mkdir_p!(lib)
    log = Path.join(dir, "calls.log")
    File.write!(log, "")

    File.write!(
      Path.join(lib, "release.sh"),
      "#!/bin/sh\necho \"release.sh $* root=$LAGRANGE_ROOT release=$LAGRANGE_RELEASE\" >> #{log}\necho 'pruning x'\n"
    )

    File.write!(Path.join(bin, "git"), "#!/bin/sh\necho \"git $*\" >> #{log}\n")
    File.chmod!(Path.join(lib, "release.sh"), 0o755)
    File.chmod!(Path.join(bin, "git"), 0o755)

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "platform-host",
          gather_facts: false,
          vars: %{
            "lagrange_product" => "demo",
            "lagrange_deploy_lib" => Path.join(dir, "lib"),
            "lagrange_build_dir" => Path.join(dir, "build")
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{"name" => "ci", "tasks_from" => "prune.yml"}
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i platform-host, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end
end
