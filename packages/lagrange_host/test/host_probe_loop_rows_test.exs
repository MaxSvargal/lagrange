# protects: mix host.probe --loop reads every tool a loop run needs and prints one row per item (deployment/FR-251/S1 to S3)
defmodule LagrangeHost.HostProbeLoopRowsTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import LagrangeHost.HostProbeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "deployment/FR-251/S3" do
    @describetag scenario: "deployment/FR-251/S3"

    test "a ready host prints one ok object per account and item and succeeds", %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {out, result} = probe(dir, root, ["--json"])

      assert result == :ok, out
      rows = out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      assert Enum.all?(rows, &(&1["status"] == "ok")), out

      for acct <- ["dev1"],
          item <- ["uv", "node", "bwrap", "docker", "buildx", "socat"] do
        assert Enum.any?(rows, &(&1["item"] == "#{acct}:#{item}")), "#{acct}:#{item} in #{out}"
      end

      refute Enum.any?(rows, &String.starts_with?(&1["item"], "dev2:")), out
    end
  end

  describe "deployment/FR-251/S1" do
    @describetag scenario: "deployment/FR-251/S1"

    test "a missing tool names the loop owner, the tool and the pin", %{tmp_dir: dir} do
      root = setup_host(dir, missing: %{"dev1" => ["uv"]})

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:uv .*0\.10\.9/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert out =~ ~r/^ok dev1:node /m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-251/S2" do
    @describetag scenario: "deployment/FR-251/S2"

    test "each Claude account is asked once with its directory, and a signed-out one names its sign-in",
         %{tmp_dir: dir} do
      answer = ~S"""
      echo "dir=${CLAUDE_CONFIG_DIR-unset}" >> "$STUB_LOG"
      case "$CLAUDE_CONFIG_DIR" in
        */claude/dev2) echo '{"loggedIn": false}' ;;
        *) echo '{"loggedIn": true}' ;;
      esac
      """

      root = setup_host(dir, answers: %{{"dev1", "claude"} => answer})
      fresh = Path.join(dir, "homes/dev1/.config/lagrange/claude/dev2")

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:agent-cli:dev1 /m, out
      assert out =~ ~r/^fail dev1:agent-cli:dev2 /m, out
      assert out =~ "next: sudo -u dev1 -i env CLAUDE_CONFIG_DIR=#{fresh} claude /login", out
      assert {:error, _} = result

      assert Enum.filter(calls(dir), &(&1 =~ ~r/^(dev1 claude |dir=)/)) == [
               "dev1 claude auth status --json",
               "dir=unset",
               "dev1 claude auth status --json",
               "dir=#{fresh}"
             ]
    end
  end

  describe "the nightly proof's row" do
    test "a proof service on another mirror prints a fail row and the probe exits 1",
         %{tmp_dir: dir} do
      answer = ~S"""
      case "$1 $2" in
        "--user is-active") echo active ;;
        "--user show")
          echo LoadState=loaded
          echo 'ExecStart={ path=/usr/local/bin/lagrange-green ; argv[]=/usr/local/bin/lagrange-green /tmp/x/mirror.git /usr/local/bin/lagrange-prepush lagrange ; ignore_errors=yes }'
          echo
          echo LoadState=loaded
          echo 'Wants=lagrange-green-full.timer'
          ;;
      esac
      """

      root = setup_host(dir, answers: %{{"dev1", "systemctl"} => answer})
      loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

      File.write!(
        loop,
        String.replace(File.read!(loop), "branch: develop}", "branch: develop, prepush: true}")
      )

      {out, result} = probe(dir, root, [])

      assert out =~
               ~r/^fail dev1:proof:lagrange .*\/tmp\/x\/mirror\.git.*\/srv\/git\/lagrange\.git/m,
             out

      assert {:error, _} = result
      assert_received {:probe_exit, 1}

      assert "dev1 systemctl --user show lagrange-green-full.service timers.target -p LoadState -p ExecStart -p Wants" in calls(
               dir
             )
    end
  end
end
