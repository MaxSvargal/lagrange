defmodule LagrangeHost.LagrangeStatusTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "platform/files/lagrange-status")

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    root = Path.join(dir, "opt")
    state = Path.join(dir, "state")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(root, "deployed"))
    File.mkdir_p!(state)
    File.ln_s!("aaa111", Path.join(root, "deployed/current"))
    File.ln_s!("bbb222", Path.join(root, "deployed/previous"))
    File.ln_s!("ccc333", Path.join(root, "deployed/previous-2"))
    now = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    File.write!(
      Path.join(state, "drift.json"),
      ~s({"checked_at": "#{now}", "changed": 0, "failed": 0})
    )

    stub(bin, "systemctl", """
    case "$1" in
      is-active) echo active ;;
      show) printf 'LoadState=loaded\\nActiveState=active\\nSubState=running\\nNRestarts=0\\n' ;;
    esac
    exit 0
    """)

    stub(
      bin,
      "df",
      ~s(printf 'Filesystem 1K-blocks Used Available Capacity Mounted\\nx 100 40 60 40%% /\\n')
    )

    ok = "signal=backup-tenants state=ok"
    stub(bin, "journalctl", "printf '%s\\n' '#{ok}'")

    {:ok, bin: bin, root: root, state: state, dir: dir}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp status(ctx) do
    System.cmd("python3", ["-I", @script],
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_ROOT", ctx.root},
        {"LAGRANGE_STATE", ctx.state},
        {"LAGRANGE_PRODUCT", "product"},
        {"LAGRANGE_GATEWAY_UNIT", "gateway.service"}
      ],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-080: lagrange-status reads the host in one call" do
    test "S1: a healthy host prints each item and exits 0", ctx do
      assert {out, 0} = status(ctx)
      assert out =~ "ok release serving=aaa111 previous=bbb222 previous-2=ccc333"
      assert out =~ "ok units none failed"
      assert out =~ "ok gateway gateway.service active (running), 0 restarts"
      assert out =~ "ok backup:backup-tenants"
      assert out =~ "ok drift"
      assert out =~ "ok volume:root 60% free"
    end

    @tag scenario: "deployment/FR-198/S4"
    @tag subject: "deployment/FR-198/S4/an-inactive-ready-unit-fails-and-names-itself"
    test "a ready unit that is not active fails and says Caddy stays stopped", ctx do
      stub(ctx.bin, "systemctl", ~s(test "$1" = is-active && echo activating; exit 3))

      assert {out, 1} = status(ctx)

      assert out =~
               "fail ready product-ready is activating; Caddy stays stopped until it is active"
    end

    @tag scenario: "deployment/FR-198/S4"
    @tag subject: "deployment/FR-198/S4/an-active-ready-unit-is-ok"
    test "an active ready unit is ok", ctx do
      assert {out, 0} = status(ctx)
      assert out =~ "ok ready"
    end

    test "S2: a failing backup signal is named with its detail, the last one deciding", ctx do
      lines = [
        "signal=restore-drill state=fail detail=old failure",
        "signal=restore-drill state=ok",
        "signal=files-snapshot state=ok",
        "signal=files-snapshot state=fail detail=restic repository locked"
      ]

      stub(ctx.bin, "journalctl", "printf '%s\\n' '#{Enum.join(lines, "' '")}'")

      assert {out, 1} = status(ctx)
      assert out =~ "fail backup:files-snapshot restic repository locked"
      assert out =~ "ok backup:restore-drill"
    end

    test "a lock-cleared signal line does not turn the last ok or fail of its unit", ctx do
      cleared = "signal=files-prune state=lock-cleared lock=l pid=1 host=h created=t"

      stub(ctx.bin, "journalctl", "printf '%s\\n' '#{cleared}' 'signal=files-prune state=ok'")
      assert {out, 0} = status(ctx)
      assert out =~ "ok backup:files-prune last signal ok"

      stub(
        ctx.bin,
        "journalctl",
        "printf '%s\\n' 'signal=files-prune state=fail detail=old' '#{cleared}'"
      )

      assert {out, 1} = status(ctx)
      assert out =~ "fail backup:files-prune old"
    end

    @tag scenario: "deployment/FR-289/S2"
    test "a summary of an older tree is a pending check, not a failure", ctx do
      File.write!(
        Path.join(ctx.state, "drift.json"),
        ~s({"checked_at": "2020-01-01T00:00:00+00:00", "changed": 2, "failed": 3, "tree": "#{String.duplicate("c", 40)}"})
      )

      stub(ctx.bin, "git", "echo #{String.duplicate("d", 40)}")

      assert {out, 0} = status(ctx)
      assert out =~ "warn drift checked ccccccccc, tree at ddddddddd; a check is pending"
    end

    @tag scenario: "deployment/FR-550/S2"
    test "a framework behind its pin, or moved since the check, is a pending check", ctx do
      [tree, live, pin] = Enum.map(["d", "e", "f"], &String.duplicate(&1, 40))
      build = Path.join(ctx.root, "build")
      File.mkdir_p!(Path.join(build, "deps/lagrange/.git"))

      stub(
        ctx.bin,
        "git",
        ~s(case "$*" in *deps/lagrange*\) echo #{live} ;; *\) echo #{tree} ;; esac)
      )

      given = fn pin, checked ->
        File.write!(
          Path.join(build, "mix.lock"),
          ~s(%{"lagrange": {:git, "git@example.com:o/lagrange.git", "#{pin}", []}})
        )

        File.write!(
          Path.join(ctx.state, "drift.json"),
          ~s({"checked_at": "#{DateTime.to_iso8601(DateTime.utc_now(:second))}", "changed": 2, "failed": 3, "tree": "#{tree}", "lagrange": "#{checked}"})
        )

        status(ctx)
      end

      assert {out, 0} = given.(pin, pin)

      assert out =~
               "warn drift deps/lagrange at eeeeeeeee, mix.lock pins fffffffff; a check is pending"

      assert {out, 0} = given.(live, pin)

      assert out =~
               "warn drift checked lagrange fffffffff, now at eeeeeeeee; a check is pending"

      assert {out, 1} = given.(live, live)
      assert out =~ "fail drift 5 findings"
    end

    test "a stale drift summary, a failed unit and a full volume each fail", ctx do
      File.write!(
        Path.join(ctx.state, "drift.json"),
        ~s({"checked_at": "2020-01-01T00:00:00+00:00", "changed": 0, "failed": 0})
      )

      stub(ctx.bin, "systemctl", "echo lagrange-drift.service loaded failed failed Drift")
      stub(ctx.bin, "df", ~s(printf 'h\\nx 100 95 5 95%% /\\n'))

      assert {out, 1} = status(ctx)
      assert out =~ "fail drift summary is"
      assert out =~ "fail units failed: lagrange-drift.service"
      assert out =~ "fail volume:root 5% free"
    end

    test "the remote command is quoted word by word" do
      assert {"ssh", ["max@h", "sudo /usr/local/bin/lagrange-status 'a b' 'it'\\''s'"]} =
               LagrangeHost.Remote.ssh("max@h", [
                 "sudo",
                 "/usr/local/bin/lagrange-status",
                 "a b",
                 "it's"
               ])
    end

    test "S3: the reader names no file under /etc" do
      refute File.read!(@script) =~ "/etc/"
    end
  end

  describe "deployment/FR-099/S3" do
    @describetag scenario: "deployment/FR-099/S3"

    @tag subject: "deployment/FR-099/S3"
    test "AXONN_ROOT names no root", ctx do
      env = [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"AXONN_ROOT", ctx.root},
        {"LAGRANGE_ROOT", nil},
        {"LAGRANGE_STATE", ctx.state},
        {"LAGRANGE_PRODUCT", "product"}
      ]

      {out, _} = System.cmd("python3", ["-I", @script], env: env, stderr_to_stdout: true)
      refute out =~ "serving=aaa111"
      refute out =~ "AXONN_ROOT"
    end
  end

  describe "deployment/FR-202/S15" do
    @describetag scenario: "deployment/FR-202/S15"

    @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
    @guest %{"lagrange_product" => "shop", "lagrange_host_owner" => "demo"}

    defp status_task(dir, vars) do
      File.write!(
        Path.join(dir, "play.yml"),
        JSON.encode!([
          %{
            hosts: "localhost",
            gather_facts: false,
            vars:
              Map.merge(vars, %{
                "lagrange_release_name" => vars["lagrange_product"],
                "lagrange_default_slot_table" => %{
                  "a" => %{"port_base" => 4000, "dist_port" => 4370}
                }
              }),
            tasks: [
              %{
                "ansible.builtin.include_role" => %{
                  "name" => "platform",
                  "tasks_from" => "status.yml",
                  "public" => true
                }
              },
              %{"ansible.builtin.debug" => %{"msg" => "READER {{ lagrange_status_reader }}"}}
            ]
          }
        ])
      )

      [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
          ["-c", "local", "--check", "play.yml"],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
          {"LAGRANGE_PRODUCT", nil}
        ]
      )
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest's reader is its own, and the owner keeps the host-wide one", %{dir: dir} do
      {out, 0} = status_task(dir, @guest)
      assert out =~ "READER /usr/local/bin/shop-status"

      {out, 0} = status_task(dir, %{"lagrange_product" => "demo"})
      assert out =~ "READER /usr/local/bin/lagrange-status"
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest's reader reads the guest's own units", ctx do
      reader = Path.join(ctx.dir, "shop-status")

      {out, status} =
        System.cmd(
          LagrangeHost.priv() <> "/bin/render.sh",
          [
            @script,
            reader,
            "@" <> Path.join(LagrangeHost.package_roles(), "platform/defaults/main.yml"),
            JSON.encode!(Map.put(@guest, "lagrange_release_name", "shop"))
          ],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out
      stub(ctx.bin, "systemctl", ~s(test "$1" = is-active && echo activating; exit 3))

      {out, 1} =
        System.cmd("python3", ["-I", reader],
          env: [
            {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
            {"LAGRANGE_ROOT", ctx.root},
            {"LAGRANGE_STATE", ctx.state},
            {"LAGRANGE_PRODUCT", nil}
          ],
          stderr_to_stdout: true
        )

      assert out =~ "fail ready shop-ready is activating"
    end
  end
end
