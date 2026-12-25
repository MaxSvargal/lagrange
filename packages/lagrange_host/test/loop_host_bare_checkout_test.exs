# protects: deployment/FR-2625, a loop checkout whose core.bare a `git init` under its GIT_DIR set is a work tree
# again after a converge and after each health collector run, whatever lock a dead process left, and the collector names it
defmodule LagrangeHost.LoopHostBareCheckoutTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @repo_yml Path.join(LagrangeHost.package_roles(), "loop_host/tasks/repo.yml")
  @collector Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-health-units")

  @stubs %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:1000:1000:$2:$STUB_HOMES/$2:/bin/sh"
|,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "journalctl" => "#!/bin/sh\nexit 0\n",
    "id" => "#!/bin/sh\necho 1000\n",
    # runuser -u ACCOUNT -- COMMAND...: the command, as this test's own user
    "runuser" => "#!/bin/sh\nshift 3\nexec \"$@\"\n"
  }

  # The flip of 2026-12-10: a bare init with no path, run under the checkout's GIT_DIR.
  defp flipped(dir, name) do
    checkout = Path.join(dir, "homes/gate/loops/#{name}")
    {_, 0} = System.cmd("git", ["init", "-q", "-b", "main", checkout])
    elsewhere = Path.join(dir, "elsewhere-#{name}")
    File.mkdir_p!(elsewhere)

    {_, 0} =
      System.cmd("sh", ["-c", "git init -q --bare -b main"],
        cd: elsewhere,
        env: [{"GIT_DIR", Path.join(checkout, ".git")}]
      )

    assert bare(checkout) == "true"
    checkout
  end

  defp bare(checkout) do
    {out, _} =
      System.cmd("git", ["config", "--file", Path.join(checkout, ".git/config"), "core.bare"])

    String.trim(out)
  end

  defp bin(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @stubs do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    bin
  end

  # The helper as the role's task calls it, with its own account and path.
  defp unbare(dir, checkout) do
    task =
      @repo_yml
      |> YamlElixir.read_from_file!()
      |> Enum.find(&(&1["name"] =~ "marked bare is a work tree again"))

    assert "lagrange-unbare {{ lagrange_acct.name }} {{ lagrange_repo_path }}" =
             task["ansible.builtin.script"]["cmd"]

    {out, 0} =
      System.cmd(Path.join(Path.dirname(@collector), "lagrange-unbare"), ["gate", checkout],
        env: [{"PATH", bin(dir) <> ":" <> System.get_env("PATH")}]
      )

    out
  end

  defp lock(checkout, minutes) do
    path = Path.join(checkout, ".git/config.lock")
    File.write!(path, "")
    File.touch!(path, System.os_time(:second) - minutes * 60)
    path
  end

  @tag scenario: "deployment/FR-2625/S1"
  test "the converge sets a bare loop checkout back to a work tree and names it", %{tmp_dir: dir} do
    checkout = flipped(dir, "lagrange")

    assert unbare(dir, checkout) == "repaired #{checkout}\n"
    assert bare(checkout) == "false"
    assert unbare(dir, checkout) == ""

    named =
      @repo_yml
      |> YamlElixir.read_from_file!()
      |> Enum.find(&(&1["name"] =~ "was marked bare is named"))

    assert named["ansible.builtin.debug"]["msg"] =~ "core.bare = true"
    assert named["ansible.builtin.debug"]["msg"] =~ "lagrange_repo_unbared.stdout"
  end

  @tag scenario: "deployment/FR-12242/S1"
  test "an empty config lock a dead process left goes, and the checkout is a work tree again", %{
    tmp_dir: dir
  } do
    checkout = flipped(dir, "lagrange")
    lock = lock(checkout, 31)

    assert unbare(dir, checkout) == "repaired #{checkout}\n"
    assert bare(checkout) == "false"
    refute File.exists?(lock)
  end

  @tag scenario: "deployment/FR-12242/S2"
  test "a fresh lock and one a process holds stay, and the line names them", %{tmp_dir: dir} do
    checkout = flipped(dir, "lagrange")
    lock = lock(checkout, 5)

    assert "unrepaired " <> fresh = unbare(dir, checkout)
    assert fresh =~ "#{lock} is not empty or under 30 minutes old"

    lock(checkout, 31)
    {:ok, held} = :file.open(lock, [:read, :raw])
    assert "unrepaired " <> named = unbare(dir, checkout)
    assert named =~ "a process holds #{lock} open"
    assert File.exists?(lock)
    :ok = :file.close(held)

    assert unbare(dir, checkout) == "repaired #{checkout}\n"
  end

  @tag scenario: "deployment/FR-2625/S2"
  test "the collector repairs a bare loop checkout as the account and writes it for the health pass",
       %{tmp_dir: dir} do
    bin = bin(dir)
    checkout = flipped(dir, "lagrange")

    {_, 0} =
      System.cmd("git", ["init", "-q", "-b", "main", Path.join(dir, "homes/gate/loops/resher")])

    units = Path.join(dir, "units")

    {out, 0} =
      System.cmd(@collector, [units, "gate"],
        env: [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"STUB_HOMES", Path.join(dir, "homes")},
          {"LAGRANGE_ID", Path.join(bin, "id")},
          {"LAGRANGE_MIX_CONF", Path.join(dir, "no-mix.env")}
        ],
        stderr_to_stdout: true
      )

    assert File.read!(Path.join(units, "bare-gate.txt")) == "repaired #{checkout}\n", out
    assert bare(checkout) == "false"
  end
end
