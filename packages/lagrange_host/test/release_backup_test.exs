defmodule LagrangeHost.ReleaseBackupTest do
  @moduledoc "`deployment/FR-145`: `release.sh activate` backs up before setup and fails closed."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @release Path.expand("../priv/bin/release.sh", __DIR__)
  @old String.duplicate("b", 40)
  @new String.duplicate("a", 40)
  @unit "demo-backup-before-setup.service"

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    deployed = Path.join(dir, "opt/deployed")
    File.mkdir_p!(bin)
    File.write!(Path.join(dir, "none.env"), "")
    File.mkdir_p!(Path.join(deployed, @new))
    File.mkdir_p!(Path.join(deployed, @old))
    File.write!(Path.join([deployed, @new, "COMMIT"]), @new)
    File.ln_s!(@old, Path.join(deployed, "current"))
    File.ln_s!(@old, Path.join(deployed, "slot-b"))
    File.write!(Path.join(dir, "active-demo@b.service"), "")

    script(bin, "systemctl", """
    #!/bin/sh
    echo "$@" >>#{dir}/calls
    case "$1" in
    cat)
      [ "$2" = #{@unit} ] && [ -f #{dir}/no-backup-unit ] && exit 1
      [ "$2" = "demo-probe@.service" ] && exit 1
      exit 0 ;;
    is-active)
      [ -f #{dir}/active-$3 ] && exit 0
      exit 3 ;;
    start)
      [ "$2" = #{@unit} ] && [ -f #{dir}/backup-fails ] && exit 1 ;;
    esac
    exit 0
    """)

    script(bin, "journalctl", "#!/bin/sh\necho 'pg_dump: connection refused'\n")
    script(bin, "health", "#!/bin/sh\nexit 0\n")

    {digest, 0} = System.cmd(@release, ["digest", Path.join(deployed, @new)], env: env(dir, bin))
    {:ok, dir: dir, bin: bin, deployed: deployed, digest: String.trim(digest)}
  end

  defp script(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  defp env(dir, bin) do
    [
      {"LAGRANGE_ROOT", Path.join(dir, "opt")},
      {"LAGRANGE_RELEASE", "demo"},
      {"LAGRANGE_PRODUCT_ENV", Path.join(dir, "none.env")},
      {"LAGRANGE_SYSTEMCTL", Path.join(bin, "systemctl")},
      {"LAGRANGE_JOURNALCTL", Path.join(bin, "journalctl")},
      {"LAGRANGE_SLOT_HEALTH", Path.join(bin, "health")},
      {"LAGRANGE_EDGE_SETTLE", "0"},
      {"LAGRANGE_DEPLOY_MARKER", Path.join(dir, "marker")},
      {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "outcome")}
    ]
  end

  defp activate(ctx, flags \\ []) do
    System.cmd(@release, ["activate"] ++ flags ++ [@new, ctx.digest],
      env: env(ctx.dir, ctx.bin),
      stderr_to_stdout: true
    )
  end

  defp calls(ctx), do: File.read!(Path.join(ctx.dir, "calls"))

  defp starts(ctx) do
    for "start " <> unit <- String.split(calls(ctx), "\n"), do: unit
  end

  describe "deployment/FR-145" do
    @tag subject: "deployment/FR-145/S1"
    test "S1: a failed backup stops the deploy before setup with the old release serving", ctx do
      File.write!(Path.join(ctx.dir, "backup-fails"), "")

      assert {out, 1} = activate(ctx)
      assert starts(ctx) == [@unit]
      assert out =~ "pg_dump: connection refused"
      assert out =~ "backup before setup of #{@new} failed (journalctl -u #{@unit})"
      assert out =~ "#{@old} is still serving"
      assert File.read_link!(Path.join(ctx.deployed, "current")) == @old
    end

    @tag subject: "deployment/FR-145/S1"

    test "S1: a backup that succeeds comes right before setup", ctx do
      assert {_, 0} = activate(ctx)
      assert [@unit, "demo-setup@a.service", "demo@a.service" | _] = starts(ctx)
    end

    @tag subject: "deployment/FR-145/S2"

    test "S2: with no unit the deploy proceeds and says no backup was taken", ctx do
      File.write!(Path.join(ctx.dir, "no-backup-unit"), "")

      assert {out, 0} = activate(ctx)
      assert out =~ "#{@unit} is not installed"
      assert out =~ "setup runs with no backup"
      refute @unit in starts(ctx)
      assert "demo-setup@a.service" in starts(ctx)
    end

    @tag subject: "deployment/FR-145/S1"

    test "S1: --in-place fails closed before it stops a slot", ctx do
      File.write!(Path.join(ctx.dir, "backup-fails"), "")

      assert {out, 1} = activate(ctx, ["--in-place"])
      assert out =~ "#{@old} is still serving"
      refute calls(ctx) =~ "stop demo@"
    end

    @tag subject: "deployment/FR-145/S1"

    test "S1: --no-start and rollback run no setup and take no backup", ctx do
      File.rm!(Path.join(ctx.dir, "active-demo@b.service"))
      assert {_, 0} = activate(ctx, ["--no-start"])
      refute calls(ctx) =~ @unit

      File.ln_s!(@old, Path.join(ctx.deployed, "previous"))

      assert {_, 0} =
               System.cmd(@release, ["rollback"],
                 env: env(ctx.dir, ctx.bin),
                 stderr_to_stdout: true
               )

      refute calls(ctx) =~ @unit
    end
  end
end
