defmodule LagrangeHost.EpmdStaleNamesTest do
  @moduledoc "`deployment/FR-217`: a converge clears epmd names whose node is gone."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()
  @script Path.join(@roles, "platform/files/product-epmd-names")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @task "This product's epmd forgets each name whose node is gone"

  @both_named """
  epmd: up and running on port 4369 with data:
  name demo_a at port 4370
  name demo_b at port 4371
  """

  @a_named """
  epmd: up and running on port 4369 with data:
  name demo_a at port 4370
  """

  @b_gone """
  LISTEN 0      4096       127.0.0.1:4369       0.0.0.0:*
  LISTEN 0      4096           [::1]:4369          [::]:*
  LISTEN 0      128          0.0.0.0:4370       0.0.0.0:*
  LISTEN 0      200        127.0.0.1:5432       0.0.0.0:*
  ESTAB  0      0          127.0.0.1:4369     127.0.0.1:41822
  ESTAB  0      0          127.0.0.1:41822    127.0.0.1:4369
  ESTAB  0      0          127.0.0.1:4369     127.0.0.1:52214
  ESTAB  0      0          127.0.0.1:43110    127.0.0.1:5432
  ESTAB  0      0          127.0.0.1:5432     127.0.0.1:43110
  """

  @with_bridged """
  epmd: up and running on port 4369 with data:
  name demo_a at port 4370
  name demo_b at port 4371
  name demo_c at port 4372
  """

  @b_gone_c_bridged """
  LISTEN 0      4096       127.0.0.1:4369       0.0.0.0:*
  LISTEN 0      4096               *:4369             *:*
  LISTEN 0      128          0.0.0.0:4370       0.0.0.0:*
  LISTEN 0      4096         0.0.0.0:4372       0.0.0.0:*
  ESTAB  0      0          127.0.0.1:4369     127.0.0.1:41822
  ESTAB  0      0          127.0.0.1:41822    127.0.0.1:4369
  ESTAB  0      0          [::ffff:127.0.0.1]:4369 [::ffff:127.0.0.1]:52214
  ESTAB  0      0          [::ffff:172.17.0.2]:4369 [::ffff:172.17.0.2]:39001
  ESTAB  0      0          10.0.0.1:4369      10.0.0.7:41000
  """

  @both_serving """
  LISTEN 0      4096       127.0.0.1:4369       0.0.0.0:*
  LISTEN 0      128          0.0.0.0:4370       0.0.0.0:*
  LISTEN 0      128          0.0.0.0:4371       0.0.0.0:*
  ESTAB  0      0          127.0.0.1:4369     127.0.0.1:41822
  ESTAB  0      0          127.0.0.1:41822    127.0.0.1:4369
  ESTAB  0      0          127.0.0.1:4369     127.0.0.1:52214
  ESTAB  0      0          127.0.0.1:52214    127.0.0.1:4369
  """

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    stub(bin, "runuser", ~s(while [ "$1" != "--" ]; do shift; done; shift; exec "$@"))

    stub(bin, "epmd", """
    if [ -f "$STUB_DIR/destroyed" ]; then cat "$STUB_DIR/names.after"; else cat "$STUB_DIR/names"; fi
    """)

    stub(bin, "ss", """
    if [ "$1" != "-K" ]; then exec cat "$STUB_DIR/ss"; fi
    echo "$*" >> "$STUB_DIR/destroy.log"
    touch "$STUB_DIR/destroyed"
    """)

    File.write!(Path.join(dir, "config"), "CONFIG_INET_DIAG=y\nCONFIG_INET_DIAG_DESTROY=y\n")
    {:ok, dir: dir, bin: bin}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp host(ctx, names, ss, names_after \\ nil) do
    File.write!(Path.join(ctx.dir, "names"), names)
    File.write!(Path.join(ctx.dir, "names.after"), names_after || names)
    File.write!(Path.join(ctx.dir, "ss"), ss)
  end

  defp env(ctx) do
    [
      {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
      {"STUB_DIR", ctx.dir},
      {"LAGRANGE_PRODUCT", "demo"},
      {"LAGRANGE_EPMD", Path.join(ctx.bin, "epmd")},
      {"LAGRANGE_EPMD_PORT", "4369"},
      {"LAGRANGE_KERNEL_CONFIGS", Path.join(ctx.dir, "config")}
    ]
  end

  defp sweep(ctx, verb) do
    System.cmd("python3", ["-I", @script, verb], env: env(ctx), stderr_to_stdout: true)
  end

  defp destroyed(ctx) do
    case File.read(Path.join(ctx.dir, "destroy.log")) do
      {:ok, log} -> String.split(log, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  defp converge(ctx, args \\ []) do
    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    vars = %{
      "lagrange_product" => "demo",
      "lagrange_epmd_names_bin" => Path.join(ctx.dir, "demo-epmd-names"),
      "lagrange_mise_data" => "/opt/mise",
      "lagrange_erlang_version" => "28.1"
    }

    File.write!(Path.join(ctx.dir, "vars.json"), JSON.encode!(vars))

    File.write!(Path.join(ctx.dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      tasks:
        - ansible.builtin.include_role:
            name: platform
            tasks_from: epmd_names
    """)

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{core}", "ansible-playbook", "-i", "localhost,"] ++
          ["-e", "@vars.json", "play.yml" | args],
        cd: ctx.dir,
        env: [{"ANSIBLE_NOCOLOR", "1"}, {"ANSIBLE_ROLES_PATH", @roles} | env(ctx)],
        stderr_to_stdout: true
      )

    assert status == 0, out
    [_, result] = Regex.run(~r/TASK \[platform : #{Regex.escape(@task)}\] \**\n(\w+):/, out)
    {result, out}
  end

  describe "deployment/FR-217/S1" do
    @describetag scenario: "deployment/FR-217/S1"

    @tag subject: "deployment/FR-217/S1"
    test "a name with no listener loses its peerless connection and is reported removed", ctx do
      host(ctx, @both_named, @b_gone, @a_named)

      assert {"removed demo_b 4371\n", 0} = sweep(ctx, "clear")
      assert destroyed(ctx) == ["-K -Htn src 127.0.0.1:4369 dst 127.0.0.1:52214"]
    end

    @tag subject: "deployment/FR-217/S1"
    test "a check names the pending removal and destroys nothing", ctx do
      host(ctx, @both_named, @b_gone, @a_named)

      assert {"pending demo_b 4371\n", 0} = sweep(ctx, "check")
      assert destroyed(ctx) == []
    end

    @tag subject: "deployment/FR-217/S1"
    test "on a kernel without socket destroy the stale name is reported and nothing is killed",
         ctx do
      host(ctx, @both_named, @b_gone, @a_named)
      File.write!(Path.join(ctx.dir, "config"), "# CONFIG_INET_DIAG_DESTROY is not set\n")

      kept = "kept demo_b 4371 the kernel cannot destroy sockets (CONFIG_INET_DIAG_DESTROY)\n"
      assert {^kept, 0} = sweep(ctx, "clear")
      assert {^kept, 0} = sweep(ctx, "check")
      assert destroyed(ctx) == []
    end

    @tag subject: "deployment/FR-217/S1"
    test "a name epmd still lists after the destroy is reported kept", ctx do
      host(ctx, @both_named, @b_gone)

      assert {"kept demo_b 4371 epmd still lists it after its connection was destroyed\n", 0} =
               sweep(ctx, "clear")
    end

    @tag subject: "deployment/FR-217/S1"
    test "the role's task reports a removal as a change, and a check run as pending", ctx do
      host(ctx, @both_named, @both_serving)
      assert {"ok", _} = converge(ctx)

      host(ctx, @both_named, @b_gone, @a_named)
      assert {"changed", _} = converge(ctx, ["--check"])
      assert destroyed(ctx) == []

      assert {"changed", out} = converge(ctx)
      assert destroyed(ctx) == ["-K -Htn src 127.0.0.1:4369 dst 127.0.0.1:52214"], out
    end
  end

  describe "deployment/FR-217/S2" do
    @describetag scenario: "deployment/FR-217/S2"

    @tag subject: "deployment/FR-217/S2"
    test "a serving node's name and connection are left alone", ctx do
      host(ctx, @both_named, @b_gone, @a_named)

      assert {_, 0} = sweep(ctx, "clear")
      refute Enum.any?(destroyed(ctx), &(&1 =~ "41822"))
      assert File.read!(Path.join(ctx.dir, "names.after")) =~ "name demo_a at port 4370"
    end

    @tag subject: "deployment/FR-217/S2"
    test "a connection from off loopback is left alone while the loopback orphan goes", ctx do
      host(ctx, @with_bridged, @b_gone_c_bridged, @a_named)

      assert {"removed demo_b 4371\n", 0} = sweep(ctx, "clear")

      assert destroyed(ctx) == [
               "-K -Htn src [::ffff:127.0.0.1]:4369 dst [::ffff:127.0.0.1]:52214"
             ]
    end
  end

  describe "deployment/FR-217/S3" do
    @describetag scenario: "deployment/FR-217/S3"

    @tag subject: "deployment/FR-217/S3"
    test "every name has a listener, so nothing is destroyed or printed", ctx do
      host(ctx, @both_named, @both_serving)

      assert {"", 0} = sweep(ctx, "clear")
      assert {"", 0} = sweep(ctx, "check")
      assert destroyed(ctx) == []
    end

    @tag subject: "deployment/FR-217/S3"
    test "an epmd that is not running holds nothing to remove", ctx do
      stub(ctx.bin, "epmd", ~s(echo "epmd: Cannot connect to local epmd"; exit 1))
      host(ctx, "", @b_gone)

      assert {"", 0} = sweep(ctx, "clear")
      assert destroyed(ctx) == []
    end

    @tag subject: "deployment/FR-217/S3"
    test "the role's task reports unchanged", ctx do
      host(ctx, @both_named, @both_serving)

      assert {"ok", _} = converge(ctx)
    end
  end
end
