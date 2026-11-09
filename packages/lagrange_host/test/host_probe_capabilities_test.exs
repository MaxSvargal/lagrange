defmodule LagrangeHost.HostProbeCapabilitiesTest do
  @moduledoc "`mix host.probe --capabilities` asks the serving release on the host (`deployment/FR-233/S2`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag subject: "Mix.Tasks.Host.Probe/capabilities-run-as-the-serving-account"

  @script Path.join(LagrangeHost.priv(), "bin/probe-capabilities.sh")

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "id"), "#!/bin/sh\necho 1001\n")
    File.write!(Path.join(bin, "lagrange-as"), "#!/bin/sh\necho \"as $*\"\n")
    for name <- ["id", "lagrange-as"], do: File.chmod!(Path.join(bin, name), 0o755)
    File.write!(Path.join(dir, "accounts.env"), "LAGRANGE_SERVE_USER=serve\n")

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"LAGRANGE_PRODUCT", "product"},
      {"LAGRANGE_RELEASE_DIR", Path.join(dir, "release")},
      {"LAGRANGE_AS_PATH", Path.join(bin, "lagrange-as")},
      {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
      {"LAGRANGE_ENV_FILE", Path.join(dir, "none.env")}
    ]

    {:ok, env: env, dir: dir, release: Path.join(dir, "release")}
  end

  defp probe(ctx), do: System.cmd("bash", [@script], env: ctx.env, stderr_to_stdout: true)

  test "without a release the script refuses with status 2", ctx do
    assert {out, 2} = probe(ctx)
    assert out =~ "no release at #{ctx.release}; deploy first"
  end

  test "the release evaluates the report as the serving account in a user namespace", ctx do
    File.mkdir_p!(Path.join(ctx.release, "bin"))
    File.write!(Path.join(ctx.release, "bin/product"), "#!/bin/sh\n")
    File.chmod!(Path.join(ctx.release, "bin/product"), 0o755)

    assert {out, 0} = probe(ctx)

    assert String.trim(out) ==
             "as -n -e serve env XDG_RUNTIME_DIR=/run/user/1001 unshare --user --map-auto " <>
               "--map-root-user -- #{ctx.release}/bin/product eval " <>
               "Lagrange.Hosting.SandboxProbe.run_capabilities()"
  end

  test "the task runs the script under the build's framework checkout as the product" do
    assert LagrangeHost.host_command(%{release: "product"}, :capabilities) == [
             "sudo",
             "-n",
             "env",
             "LAGRANGE_PRODUCT=product",
             "/opt/product/build/deps/lagrange/packages/lagrange_host/priv/bin/probe-capabilities.sh"
           ]
  end
end
