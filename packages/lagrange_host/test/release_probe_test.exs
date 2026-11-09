defmodule LagrangeHost.ReleaseProbeTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @release Path.expand("../priv/bin/release.sh", __DIR__)
  @old String.duplicate("b", 40)
  @new String.duplicate("a", 40)

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    deployed = Path.join(dir, "opt/deployed")
    File.mkdir_p!(bin)
    File.write!(Path.join(dir, "none.env"), "")
    File.mkdir_p!(Path.join(deployed, @new))
    File.write!(Path.join([deployed, @new, "COMMIT"]), @new)

    File.write!(Path.join(bin, "systemctl"), """
    #!/bin/sh
    echo "$@" >>#{dir}/calls
    case "$1" in
    cat)
      [ -f #{dir}/no-probe-unit ] && exit 1
      exit 0 ;;
    is-active)
      [ -f #{dir}/active-$3 ] && exit 0
      exit 3 ;;
    start)
      case "$2" in
      axonn-probe@*)
        slot="${2#axonn-probe@}"
        f="#{dir}/probe-${slot%.service}"
        code="$(head -n 1 "$f")"
        tail -n +2 "$f" >"$f.next"
        mv "$f.next" "$f"
        exit "${code:-0}" ;;
      axonn-setup@*)
        [ -f #{dir}/setup-fails ] && exit 1 ;;
      esac ;;
    esac
    exit 0
    """)

    File.chmod!(Path.join(bin, "systemctl"), 0o755)
    File.write!(Path.join(bin, "journalctl"), "#!/bin/sh\ncat #{dir}/journal 2>/dev/null\n")
    File.chmod!(Path.join(bin, "journalctl"), 0o755)
    File.write!(Path.join(bin, "health"), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, "health"), 0o755)

    {digest, 0} = System.cmd(@release, ["digest", Path.join(deployed, @new)], env: env(dir, bin))

    {:ok, dir: dir, bin: bin, deployed: deployed, digest: String.trim(digest)}
  end

  defp env(dir, bin) do
    [
      {"LAGRANGE_ROOT", Path.join(dir, "opt")},
      {"LAGRANGE_RELEASE", "axonn"},
      {"LAGRANGE_PRODUCT_ENV", Path.join(dir, "none.env")},
      {"LAGRANGE_SYSTEMCTL", Path.join(bin, "systemctl")},
      {"LAGRANGE_JOURNALCTL", Path.join(bin, "journalctl")},
      {"LAGRANGE_SLOT_HEALTH", Path.join(bin, "health")},
      {"LAGRANGE_EDGE_SETTLE", "0"},
      {"LAGRANGE_DEPLOY_MARKER", Path.join(dir, "marker")},
      {"LAGRANGE_DEPLOY_OUTCOME", Path.join(dir, "outcome")}
    ]
  end

  defp serve_old(ctx) do
    File.ln_s!(@old, Path.join(ctx.deployed, "current"))
    File.ln_s!(@old, Path.join(ctx.deployed, "slot-b"))
    File.mkdir_p!(Path.join(ctx.deployed, @old))
    File.write!(Path.join(ctx.dir, "active-axonn@b.service"), "")
  end

  defp probes(ctx, slot, codes) do
    File.write!(Path.join(ctx.dir, "probe-#{slot}"), Enum.join(codes, "\n") <> "\n")
  end

  defp activate(ctx) do
    System.cmd(@release, ["activate", @new, ctx.digest],
      env: env(ctx.dir, ctx.bin),
      stderr_to_stdout: true
    )
  end

  defp calls(ctx), do: File.read!(Path.join(ctx.dir, "calls"))

  defp outcome(ctx) do
    case File.read(Path.join(ctx.dir, "outcome")) do
      {:ok, text} -> String.trim(text)
      _ -> ""
    end
  end

  describe "deployment/FR-088: a failing sandbox launch and the deploy" do
    test "S1: both slots failing switches and records degraded", ctx do
      serve_old(ctx)
      probes(ctx, "a", [1])
      probes(ctx, "b", [1])

      assert {_, 0} = activate(ctx)
      assert calls(ctx) =~ "start axonn@a.service"
      assert outcome(ctx) == "degraded"
    end

    test "S1: no serving release switches and records degraded", ctx do
      probes(ctx, "a", [1])

      assert {_, 0} = activate(ctx)
      assert outcome(ctx) == "degraded"
    end

    test "S2: a candidate that fails every probe is refused before setup", ctx do
      serve_old(ctx)
      probes(ctx, "a", [1, 1])
      probes(ctx, "b", [0])

      assert {out, 1} = activate(ctx)
      assert out =~ @new and out =~ @old
      refute calls(ctx) =~ "axonn-setup"
      refute calls(ctx) =~ "start axonn@a.service"
      assert outcome(ctx) == ""
      assert File.read_link!(Path.join(ctx.deployed, "current")) == @old
    end

    test "S3: a candidate that fails once and then passes is switched to", ctx do
      serve_old(ctx)
      probes(ctx, "a", [1, 0])
      probes(ctx, "b", [0])

      assert {_, 0} = activate(ctx)
      assert calls(ctx) =~ "start axonn@a.service"
      assert outcome(ctx) == ""
      assert File.read_link!(Path.join(ctx.deployed, "current")) == @new
    end
  end

  describe "the deploy marker" do
    test "one that cannot be written at the products own path is named and the deploy goes on",
         ctx do
      serve_old(ctx)
      probes(ctx, "a", [0])

      assert {out, 0} =
               System.cmd(@release, ["activate", @new, ctx.digest],
                 env:
                   List.keystore(
                     env(ctx.dir, ctx.bin),
                     "LAGRANGE_DEPLOY_MARKER",
                     0,
                     {"LAGRANGE_DEPLOY_MARKER", nil}
                   ),
                 stderr_to_stdout: true
               )

      assert out =~ "WARNING: cannot write the deploy marker /run/axonn-deploy/axonn/active"
      assert File.read_link!(Path.join(ctx.deployed, "current")) == @new
    end
  end

  describe "deployment/FR-098: a host without the probe unit" do
    @tag subject: "deployment/FR-098/S3"
    test "the deploy switches without probing a sandbox", ctx do
      serve_old(ctx)
      File.write!(Path.join(ctx.dir, "no-probe-unit"), "")

      assert {_, 0} = activate(ctx)
      refute calls(ctx) =~ "start axonn-probe@"
      assert calls(ctx) =~ "start axonn@a.service"
      assert outcome(ctx) == ""
    end
  end

  describe "platform/FR-073: the doctor runs before the slot switch" do
    @setup_unit Path.expand(
                  "../priv/ansible/roles/platform/templates/product-setup@.service.j2",
                  __DIR__
                )

    @tag subject: "platform/FR-073/doctor-stops-before-the-switch"
    test "a release whose doctor fails a key stops before the switch, naming the key", ctx do
      serve_old(ctx)
      probes(ctx, "a", [0])
      File.write!(Path.join(ctx.dir, "setup-fails"), "")

      File.write!(
        Path.join(ctx.dir, "journal"),
        "ok product\nfail identity_base_url `config :lagrange_kernel, :identity_base_url` is not set.\n"
      )

      assert {out, 1} = activate(ctx)
      assert out =~ "fail identity_base_url `config :lagrange_kernel, :identity_base_url`"
      assert out =~ "#{@old} is still serving"
      refute calls(ctx) =~ "start axonn@a.service"
      assert File.read_link!(Path.join(ctx.deployed, "current")) == @old
    end

    @tag subject: "platform/FR-073/setup-unit-runs-the-doctor-first"
    test "the slot's setup unit runs the doctor before the setup" do
      [pre, start] =
        Regex.scan(~r/^Exec(?:StartPre|Start)=.*$/m, File.read!(@setup_unit)) |> List.flatten()

      assert pre =~ ~r/^ExecStartPre=.* eval Lagrange.Platform.Application.doctor!\(\)$/
      assert start =~ "{{ lagrange_release_module }}.setup()"
    end
  end
end
