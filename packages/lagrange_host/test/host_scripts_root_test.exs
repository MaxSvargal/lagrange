defmodule LagrangeHost.HostScriptsRootTest do
  @moduledoc "`deployment/FR-095/S3`: the host scripts find the product from its `ops/host.exs`."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @script Path.join(LagrangeHost.priv(), "bin/pg-upgrade.sh")

  defp stub(bin, name) do
    path = Path.join(bin, name)

    File.write!(path, """
    #!/usr/bin/env bash
    printf '%s %s\\n' #{name} "$*" >> "$STUB_LOG"
    [ "$1" = h ] && [ "$2" = mktemp ] && echo /tmp/remote
    exit 0
    """)

    File.chmod!(path, 0o755)
  end

  defp run(root, elsewhere, args, env \\ []) do
    bin = Path.join(root, "bin")
    log = Path.join(root, "calls.log")
    File.mkdir_p!(bin)
    stub(bin, "ssh")
    stub(bin, "scp")

    {out, status} =
      System.cmd(@script, ["--push", "h" | args],
        cd: elsewhere,
        env: [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"STUB_LOG", log},
          {"LAGRANGE_PLAYBOOK", nil} | env
        ],
        stderr_to_stdout: true
      )

    {out, status, File.read(log)}
  end

  describe "deployment/FR-095/S3" do
    @describetag scenario: "deployment/FR-095/S3"

    @tag subject: "deployment/FR-095/S3"
    test "pg-upgrade.sh run elsewhere reads the playbook from the product's host.exs",
         %{tmp_dir: tmp} do
      product = Path.join(tmp, "product")
      elsewhere = Path.join(tmp, "elsewhere")
      File.mkdir_p!(Path.join(product, "ops"))
      File.mkdir_p!(elsewhere)

      File.write!(
        Path.join(product, "ops/host.exs"),
        inspect(%{release: "demo", playbook: "deploy/site.yml"})
      )

      {out, 0, {:ok, calls}} = run(tmp, elsewhere, ["--root", product])
      assert calls =~ "--playbook /opt/demo/deployed/current/deploy/site.yml", out

      File.rm!(Path.join(tmp, "calls.log"))

      {out, 0, {:ok, calls}} = run(tmp, elsewhere, [], [{"LAGRANGE_PRODUCT_ROOT", product}])
      assert calls =~ "--playbook /opt/demo/deployed/current/deploy/site.yml", out
    end

    @tag subject: "deployment/FR-095/S3"
    test "without a product root it names the missing host.exs", %{tmp_dir: tmp} do
      {out, status, calls} = run(tmp, tmp, ["--root", Path.join(tmp, "none")])

      assert status != 0
      assert calls == {:error, :enoent}
      assert out =~ "none/ops/host.exs"
    end
  end
end
