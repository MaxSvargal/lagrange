# protects: `mix host.probe --loop` fails with the numbers on a low watch limit or a bwrap without namespaces, names an engine that does not answer or is not rootless, asks a pool account that is another user's sign-in as that user, and reads socat, buildx and the phx_new archive back (deployment/FR-251/S4 to S6, SCR-003 S6)
defmodule LagrangeHost.HostProbeLoopFacilitiesTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import LagrangeHost.HostProbeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "deployment/FR-251/S4" do
    @describetag scenario: "deployment/FR-251/S4"

    test "a low watch limit and a bwrap that cannot create a namespace fail with the numbers", %{
      tmp_dir: dir
    } do
      root =
        setup_host(dir,
          answers: %{
            {"dev1", "bwrap"} => "echo 'bwrap: Operation not permitted' >&2; exit 1"
          },
          watches: %{"dev1" => 8192}
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:inotify-watches .*8192.*524288/m, out
      assert out =~ ~r/^fail dev1:bwrap .*kernel\.apparmor_restrict_unprivileged_userns/m, out
      assert {:error, _} = result
    end

    test "the floor is the role's value from the declaration, not a constant", %{tmp_dir: dir} do
      root = setup_host(dir, floor: 1_048_576)

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:inotify-watches .*524288.*1048576/m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-251/S5" do
    @describetag scenario: "deployment/FR-251/S5"

    test "docker that does not answer and a named test server", %{tmp_dir: dir} do
      root =
        setup_host(dir,
          test_env: ["dev1"],
          answers: %{
            {"dev1", "docker"} => "echo 'Cannot connect to the Docker daemon' >&2; exit 1"
          }
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:docker .*docker\.service/m, out
      assert out =~ ~r/^warn dev1:test-server .*LAGRANGE_TEST_DATABASE_URL/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert {:error, _} = result
    end

    test "docker that is not rootless", %{tmp_dir: dir} do
      root =
        setup_host(dir,
          answers: %{
            {"dev1", "docker"} =>
              "case \"$1\" in info) echo '[name=seccomp]' ;; buildx) echo ok ;; esac"
          }
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:docker .*rootless/m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-251/S6" do
    @describetag scenario: "deployment/FR-251/S6"

    test "a pool account that is the sign-in of another user is asked as that user alone",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])
      loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")
      File.write!(loop, String.replace(File.read!(loop), "  - {name: dev2}", "  - {user: dev2}"))

      bin = Path.join(dir, "bin/dev2")
      File.mkdir_p!(bin)
      File.mkdir_p!(Path.join(dir, "homes/dev2"))

      File.write!(Path.join(bin, "claude"), ~S"""
      #!/bin/sh
      echo "dev2 claude $* dir=${CLAUDE_CONFIG_DIR-unset}" >> "$STUB_LOG"
      echo '{"loggedIn": false}'
      """)

      File.chmod!(Path.join(bin, "claude"), 0o755)

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:agent-cli:dev1 /m, out
      refute out =~ "dev1:agent-cli:dev2", out
      assert out =~ ~r/^fail dev2:agent-cli:dev2 /m, out
      assert out =~ "next: sudo -u dev2 -i claude /login", out
      assert {:error, _} = result

      assert Enum.filter(calls(dir), &(&1 =~ ~r/^dev[12] claude /)) == [
               "dev1 claude auth status --json",
               "dev2 claude auth status --json dir=unset"
             ]

      assert Enum.filter(calls(dir), &String.starts_with?(&1, "dev2 ")) ==
               ["dev2 claude auth status --json dir=unset"]
    end
  end

  describe "SCR-003 S6" do
    @describetag subject: "LagrangeHost.LoopProbe.items/4"

    test "socat, buildx for the rootless engine and the phx_new archive are read back", %{
      tmp_dir: dir
    } do
      root =
        setup_host(dir,
          missing: %{"dev1" => ["socat"]},
          answers: %{
            {"dev1", "mix"} => "echo '* hex-2.4.1'",
            {"dev1", "docker"} => """
            case "$1" in
              info) echo "[name=rootless]" ;;
              buildx) echo "unknown command buildx" >&2; exit 1 ;;
            esac
            """
          }
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:socat /m, out
      assert out =~ ~r/^fail dev1:buildx /m, out
      assert out =~ ~r/^fail dev1:phx_new /m, out
      assert out =~ ~r/^ok dev1:uv /m, out
      assert {:error, _} = result
    end

    test "the phx_new archive is read from the account's own Mix home, not the toolchain's", %{
      tmp_dir: dir
    } do
      root =
        setup_host(dir,
          answers: %{
            {"dev1", "mix"} => """
            if [ -n "$MIX_HOME$MIX_ARCHIVES" ]; then echo '* hex-2.4.1'; else echo '* phx_new-1.8.16'; fi
            """
          }
        )

      toolchain = [
        {"MIX_HOME", "/opt/mise/elixir/.mix"},
        {"MIX_ARCHIVES", "/opt/mise/elixir/.mix/archives"}
      ]

      {out, _result} = probe(dir, root, [], toolchain)

      assert out =~ ~r/^ok dev1:phx_new /m, out
    end

    test "buildx is read with the account's own engine socket", %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {_out, :ok} = probe(dir, root, [])

      assert Enum.any?(calls(dir), &(&1 =~ "dev1 docker buildx version"))
    end
  end
end
